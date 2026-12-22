"""Falls Park where it really lies: the Reedy's lip, the main chute, the east rapids, the great boulder and the west ledges.

Every slab was traced from the air photo and set to the City's survey heights (docs in build/round-2026-12-21/PLAN.md; the
photos themselves are private and stay out of the repository). World axes: x east, z south, y up, metres. The model is
written in Falls Park's own frame (heading 188 about (0, FALLS_Y, 95.6)), like the bridge (game/world/liberty.gd).
Run:  PYTHONDONTWRITEBYTECODE=1 python3 assets-src/landmarks/falls_2026.py [OUTDIR] [--install]
--install also writes game/assets/v3/falls_core.glb and game/data/falls_field.bin (the heights the game asks for: ground, top of the
stones, water level). The paths come from tools/falls_paths_2026.py, the bridge from game/world/liberty.gd.
"""
import json, math, os, sys, time
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
from stone import Field, slab, boulder, cut, simplify, shade_normals, vnoise
import liberty_2026 as LB

ROOT = Path(__file__).resolve().parents[2]
CX, SX, OY, OZ = -0.990268, 0.139173, -3.078578, 95.6
def to_local(P):
    P = np.asarray(P, float); x, y, z = P[..., 0], P[..., 1] - OY, P[..., 2] - OZ
    return np.stack([CX * x - SX * z, y, SX * x + CX * z], -1)
def dir_local(N):
    N = np.asarray(N, float); return np.stack([CX * N[..., 0] - SX * N[..., 2], N[..., 1], SX * N[..., 0] + CX * N[..., 2]], -1)
def to_world(x, z): return CX * x + SX * z, OZ - SX * x + CX * z

G = np.fromfile(Path(__file__).with_name("falls_ground.bin"), "<f4").reshape(281, 221).astype(float)   # the game's ground, z -80..200, x -100..120
def ground(x, z):
    u, v = np.clip(np.asarray(x, float) + 100, 0, 219.999), np.clip(np.asarray(z, float) + 80, 0, 279.999)
    i, j = u.astype(int), v.astype(int); f, g = u - i, v - j
    return (G[j, i] * (1 - f) + G[j, i + 1] * f) * (1 - g) + (G[j + 1, i] * (1 - f) + G[j + 1, i + 1] * f) * g
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

# ---------------------------------------------------------------- water levels
RIVER = ((-28, .42), (-12, .41), (0, .34), (12, .20), (16, .02), (20, -.18), (24, -.40), (28, -.70), (32, -1.02), (36, -1.40), (40, -1.85), (44, -2.30), (47, -2.62), (52, -3.1))
def river_y(z): return np.interp(z, *zip(*RIVER))
POOL, LOWER = -10.90, ((84, -13.05), (100, -13.25), (120, -13.76), (130, -13.92), (140, -14.10), (143.4, -14.19), (150, -14.25))     # both ends meet the game's own river (world_builder.river_water_y)

# ---------------------------------------------------------------- the stones
TAN, BLOCK, BOULDER, WET, GREY, RIVER_ROCK = "tan", "block", "boulder", "wet", "grey", "river"

def stones(stage=None):
    F = Field((-24, -14.6, -37), (50, 2.6, 145), .22)
    n = [0]
    def S(poly, tops, bottom, paint, batter=3, chamfer=None, k=.24, rough=.10, blend=.22, **t):
        n[0] += 1; p, b = slab(poly, tops if isinstance(tops, list) else [tops], bottom, batter, chamfer, n[0]); F.add(p, b, k, rough, blend, paint=paint, **t)
    def shrink(poly, d):
        from shapely.geometry import MultiPoint
        q = MultiPoint(poly).convex_hull.buffer(-d, join_style=2); return list(q.exterior.coords)[:-1]
    def layered(poly, top, bottom, paint=TAN, sheets=((1.05, 0), (1.25, .38), (9, .16)), steps=3, edges=None, **o):   # split granite: sheets with a shadow line between them
        x, z, y, toward, dip = top; d = 0.0
        for i, (thick, inset) in enumerate(sheets):
            lo = max(bottom, y - d - thick)
            S(shrink(poly, inset) if inset else poly, (x, z, y - d, toward, dip), lo - .05, paint if i < 2 else WET, batter=(6, -3, 4)[min(i, 2)], chamfer=(.30, 48) if i == 0 else None, k=.20 if i == 0 else .26, **o)
            d += thick
            if y - d <= bottom: break
        r = np.random.default_rng(int(abs(x * 31 + z * 17)) + 7); q = list(poly); cx, cz = np.mean([a for a, _ in q]), np.mean([b for _, b in q])
        for i in r.choice(edges if edges else len(q), min(steps, len(edges or q)), replace=False):                                   # corners that broke away and settled lower
            a, b = q[i], q[(i + 1) % len(q)]; mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2; L = math.hypot(b[0] - a[0], b[1] - a[1]); ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L; ox, oz = mx - cx, mz - cz; o_ = math.hypot(ox, oz); ox, oz = ox / o_, oz / o_
            hw, out = L * r.uniform(.28, .5), r.uniform(.35, 1.0); P4 = [(mx + ux * hw * s_ + ox * k_, mz + uz * hw * s_ + oz * k_) for s_, k_ in ((-1.1, -1.2), (1.05, -1.2), (.8, out), (-.7, out * r.uniform(.6, 1.1)))]
            S(P4, (mx, mz, y - r.uniform(.34, .62) - math.tan(math.radians(dip)) * ((mx - x) * math.sin(math.radians(toward)) + (mz - z) * math.cos(math.radians(toward))), toward, dip + r.uniform(0, 4)), max(bottom, y - 1.9), paint, batter=2, chamfer=(.2, 45), k=.18)
    def B(c, size, paint, yaw=0, top=None, seed=None, faces=12, k=.24, rough=.12, flat=0, lean=(0, 0), blend=.12):
        n[0] += 1; c = list(c)
        if top is not None: c = [c[0], top - size[1] * .46, c[1]]
        p, b = boulder(c, size, yaw, seed if seed is not None else n[0], faces, flat, lean); F.add(p, b, k, rough, blend, paint=paint)

    # --- bedrock: the ledge the river runs over, in dark wet stone
    bed = lambda x, z, y, a=0, d=5.5: (x, z, y, a, d)
    S([(-5, 30), (7, 30), (7, 46.5), (4, 48.2), (-1, 48), (-5, 45.5)], bed(1, 40, -2.32), -9, WET, k=.4, rough=.2)
    S([(6.2, 30), (22.8, 30), (22.8, 47), (20, 49.3), (9.5, 49.8), (6.6, 47)], bed(14, 40, -2.36), -9, WET, k=.35, rough=.2)
    S([(22, 30), (39, 30), (39, 44.6), (33, 45.6), (27, 46.9), (22, 47.7)], bed(30, 40, -2.34), -9, WET, k=.35, rough=.2)
    # west terrace
    S([(-13.5, 55), (-11, 49.5), (-4, 47), (6.8, 50), (7.7, 57), (7.2, 62.0), (3.6, 62.9), (-1.6, 61.7), (-6, 62.0), (-11.6, 60.2)], bed(-2, 55, -4.72, 0, 3.2), -12.4, WET, batter=2, k=.38, rough=.22)
    S([(-4.4, 43.2), (-.5, 43.0), (-.3, 50.0), (-4.6, 50.4)], [(-2.4, 44.6, -2.62, 0, 6), (-2.4, 46.4, -2.95, 0, 29)], -9, WET, k=.3, rough=.14)
    # the main chute: a gentle slide, then the brink
    S([(2.6, 44.6), (7.3, 44.4), (10.6, 49), (14.2, 56.2), (14.7, 59.6), (13.0, 60.9), (7.2, 60.5), (6.0, 56), (3.9, 49.5)], [(6.3, 47, -2.98, 19, 13), (8.6, 53.6, -4.55, 19, 21.5)], -12.6, WET, batter=0, k=.42, rough=.16)
    # the ramp between the two falls, with one tan slab lying on it
    S([(11.8, 49.3), (22.2, 48.8), (23.6, 57), (22, 62.6), (14.5, 61.8), (13, 57)], [(17, 50.5, -5.1, 0, 14), (17, 55.5, -6.5, 5, 24)], -12.6, WET, k=.42, rough=.24)
    S([(13.1, 52.1), (16.3, 51.4), (18.0, 57.4), (14.7, 59.2)], (15.4, 55.2, -5.55, 28, 21), -9, TAN, chamfer=(.25, 45), k=.2)
    S([(18.6, 51.6), (21.4, 51.2), (22.2, 55.2), (19.7, 56.6)], (20.4, 53.8, -5.35, 12, 19), -9, WET, chamfer=(.25, 45), k=.22)
    # the east rapids: a broad dome that steepens toward the pool
    S([(22, 46), (28, 45), (34, 43.8), (39, 45.5), (39.2, 55), (37.8, 61.5), (33.8, 66.6), (30, 70), (26.4, 70), (23.8, 64.5), (22.2, 57), (21, 50.5)],
      [(29, 47, -3.75, 2, 11), (29, 56.4, -5.55, 0, 26), (24.0, 60, -7.7, -62, 33), (35.4, 58, -6.9, 52, 32), (29, 64.4, -9.55, 0, 40)], -13.6, WET, batter=4, k=.62, rough=.26)
    S([(20.8, 44.4), (27.6, 43.8), (28.2, 46.9), (22.1, 48.4)], (24.5, 46, -3.0, 0, 4), -7, WET, k=.28)
    # below the west ledges, the lower floor
    S([(-14, 60), (7.4, 60.6), (10.2, 66), (10.4, 77), (8, 84.6), (-8, 84.6), (-14, 76)], bed(0, 71, -10.72, 5, 2.6), -14.4, WET, k=.5, rough=.22)

    S([(8.2, 78.8), (36, 77.6), (36.6, 83), (30, 86.2), (20, 86.8), (7.6, 85.6)], [(22, 79.5, -11.12, 0, 3), (22, 81.5, -11.3, 0, 20)], -14.8, WET, batter=8, k=.5, rough=.24)      # the sill the pool spills over
    # --- the lip: broad tan slabs, dry at low water
    layered([(5.6, 44.8), (9.8, 43.0), (14, 40.9), (16.6, 40.1), (18.3, 40.3), (20, 41.7), (21.0, 45.1), (21.6, 48.7), (20, 49.9), (15.3, 50.8), (9.8, 50.3), (6.4, 47.6)], (13.6, 46, -1.50, 28, 3.6), -7.4)
    layered([(9.4, 38.5), (13.6, 36.3), (16.2, 37.0), (17.4, 38.7), (13.9, 40.4), (9.6, 42.1), (7.2, 42.4)], (12.4, 39.3, -1.28, 15, 4), -4.6)
    layered([(22.8, 36), (27, 34.2), (30.6, 35.4), (31.8, 40), (31.4, 43.3), (28.5, 45.2), (24.4, 44.9), (22.4, 42.4), (22.0, 38.4)], (27, 40, -1.42, 22, 4.5), -4.8, sheets=((.95, 0), (9, .3)))
    layered([(-.3, 43.0), (1.9, 42.2), (3.3, 44.8), (2.5, 48.2), (.3, 48.9), (-.6, 46.2)], (1.2, 45.9, -1.98, -8, 4), -6.4, sheets=((1.0, 0), (9, .3)))
    layered([(1.0, 49.2), (4.3, 47.3), (6.4, 49.1), (7.1, 53.0), (5.3, 56.0), (2.0, 56.3), (.1, 53.6)], (3.7, 51.8, -2.62, -12, 5), -6.6)
    S([(33.6, 34.6), (36.8, 33.6), (38.6, 38.0), (37.2, 41.2), (34.2, 40.4)], (36, 37.6, -1.05, 10, 4), -4, TAN, chamfer=(.3, 48), k=.22)
    # --- west ledges
    layered([(-10.2, 53.6), (-4.6, 51.6), (-.4, 52.9), (.9, 57.4), (-.2, 61.7), (-5.6, 62.3), (-9.8, 60.2)], (-4.6, 57, -3.92, 0, 3), -10.4, sheets=((1.15, 0), (1.5, .5), (9, .15)), edges=(0, 1, 5, 6), steps=2)
    layered([(4.8, 57.0), (6.5, 56.5), (7.1, 60.0), (6.6, 62.8), (4.7, 62.6)], (5.9, 59.6, -4.78, 0, 5), -10.6, sheets=((1.2, 0), (9, .2)), steps=0)
    S([(-2.6, 62.0), (.2, 61.6), (.6, 63.7), (-1.9, 64.5)], (-1, 63, -8.0, 0, 9), -11.4, WET, k=.24)
    S([(5.0, 62.4), (6.8, 62.0), (7.4, 64.3), (5.2, 65.0)], (6.1, 63.6, -8.6, 15, 10), -11.4, WET, k=.24)
    S([(-8.0, 62.0), (-4.6, 61.8), (-4.2, 63.6), (-7.4, 64.6)], (-6, 63, -9.2, 0, 8), -11.4, WET, k=.24)
    # --- the low floor in front of them: two wide smooth tables with a tea-coloured pool between
    T3 = dict(sheets=((.9, 0), (9, .3)), steps=4)
    layered([(-9.8, 66.8), (-5.4, 64.8), (-2.9, 65.8), (-1.6, 69.6), (-3.0, 73.2), (-7.2, 74.0), (-10.4, 71.4)], (-5.6, 69.4, -9.86, 10, 2.4), -12.6, **T3)
    layered([(-1.9, 72.6), (1.0, 68.6), (4.6, 67.6), (8.0, 70.6), (9.6, 74.6), (9.0, 80.4), (3.4, 83.8), (-3.0, 83.2), (-4.8, 77.6)], (2.2, 76.2, -10.12, 18, 2.2), -13.2, **T3)
    layered([(-13.2, 75.2), (-8.6, 75.4), (-6.3, 78.4), (-6.6, 83.4), (-12.8, 83.8)], (-9.6, 79.2, -10.28, 30, 3), -13.0, **T3)
    # --- the great boulder between the falls: a tilted sunny face, a dark cap behind
    n[0] += 1; pl, bx = cut((18.3, -7.9, 64.9), [((-.30, .90, .30), 2.95), ((-.05, .52, .86), 3.55), ((.10, -.30, .95), 3.75), ((-.74, .30, .60), 3.75), ((-.97, -.12, .10), 4.0), ((-.62, .45, -.64), 3.9), ((.05, .35, -.94), 4.0), ((0, -.4, -.9), 4.1),
                                                 ((.70, .62, .30), 3.65), ((.96, -.10, .25), 4.35), ((.72, .40, -.56), 4.05), ((.55, -.45, .70), 4.2), ((-.6, -.5, .62), 4.1), ((0, -1, 0), 5.4)])
    F.add(pl, bx, .22, .13, .2, paint=BOULDER)
    n[0] += 1; pl, bx = cut((16.0, -6.3, 61.9), [((-.35, .93, -.05), 1.75), ((.10, .55, .83), 1.7), ((-.90, .25, .30), 1.9), ((-.5, .3, -.8), 1.9), ((.85, .45, 0), 1.9), ((.2, .1, -1), 1.9), ((-.6, -.6, .5), 2.1), ((0, -1, 0), 5)])
    F.add(pl, bx, .20, .10, .16, paint=BOULDER)
    # --- fallen orange blocks at the foot of the main chute
    for x, z, sx, sy, sz, top, yaw, sd in ((6.4, 68.9, 3.6, 2.9, 2.7, -8.0, 24, 4), (9.3, 70.6, 3.7, 3.3, 2.9, -7.75, -18, 9), (7.6, 72.9, 3.5, 2.7, 2.7, -8.75, 40, 12), (10.6, 74.0, 3.3, 3.1, 2.8, -8.95, 8, 21),
                                           (4.9, 72.3, 2.2, 1.9, 1.8, -9.35, -30, 5), (9.0, 76.2, 2.7, 2.1, 2.1, -9.6, 55, 7), (4.2, 69.2, 1.9, 1.7, 1.5, -9.4, 10, 15), (12.4, 76.6, 2.0, 1.7, 1.7, -10.1, 33, 25), (17.2, 76.2, 3.5, 2.9, 2.8, -9.3, -12, 31)):
        B((x, z), (sx, sy, sz), BLOCK, yaw, top, sd, faces=10, k=.2, rough=.10)
    # --- east side: the pale boulder under the old wall, the rust-coloured one at the water, blocks under the plaza
    S([(36.2, 53.2), (39.4, 51.2), (42.4, 52.6), (42.3, 56.2), (39.2, 58.0), (36.5, 56.6)], [(39.3, 54.6, -1.95, -20, 9), (37.4, 56.4, -3.1, -45, 42)], -7.5, BOULDER, batter=-6, chamfer=(.9, 36), k=.34, rough=.15)
    B((34.7, 67.4), (3.4, 2.7, 2.6), BLOCK, 20, -9.35, 44, faces=11)
    B((36.9, 63.4), (4.0, 4.4, 3.6), GREY, -10, -7.9, 45, flat=.6); B((38.8, 59.9), (4.6, 4.8, 3.9), GREY, 30, -6.0, 46, flat=.6); B((41.2, 62.6), (3.6, 3.4, 3.0), GREY, 5, -4.9, 47, flat=.6)
    r = np.random.default_rng(12)
    xs_ = np.arange(33, 47, .1)
    for i in range(10):                                                                            # rocks laid in courses up the bank below the round plaza, as the gardeners built it
        z = 63.6 + r.uniform(0, .8) + .30 * i; end = 87.0 - .45 * i; top_ = -9.75 + .62 * i
        while z < end:
            w = r.uniform(1.5, 3.0); h_ = land(xs_, np.full(xs_.shape, z + w / 2)); k_ = np.nonzero(h_ > top_ - .25)[0]
            if len(k_) and h_[k_[0]] < top_ + 2.2:
                x0 = float(xs_[k_[0]]) - .85 + r.uniform(-.14, .14); x1 = x0 + 2.4
                S([(x0, z + .05), (x0 + r.uniform(-.14, .14), z + w - .05), (x1, z + w - .05), (x1, z + .05)], (x0, z + w / 2, top_ + r.uniform(-.03, .03), r.uniform(0, 360), r.uniform(0, 1.6)), top_ - .78, GREY if r.random() < .72 else TAN, batter=5, chamfer=(.14, 45), k=.10, rough=.07, blend=.05)
            z += w
    B((40.4, 91.2), (8.2, 6.4, 6.4), GREY, 20, -3.1, 71, faces=13, k=.3, rough=.2, flat=1); B((36.6, 89.4), (4.6, 4.6, 3.8), GREY, -30, -6.0, 72, faces=11, k=.26, rough=.16)
    # --- the way across, as people really hop it: flat stones along the sill, from the west tables to the east bank
    for i, (x, z, sx, sz) in enumerate(((11.0, 79.8, 2.6, 2.2), (13.7, 79.0, 2.4, 2.0), (16.5, 79.9, 3.0, 2.2), (19.3, 78.9, 2.2, 2.4), (22.2, 79.5, 3.3, 2.4), (25.2, 80.5, 2.3, 2.1), (28.0, 79.9, 2.9, 2.5), (30.8, 80.9, 2.4, 2.0), (33.6, 80.0, 3.0, 2.4), (36.2, 79.0, 2.8, 2.6))):
        B((x, z), (sx, 1.8, sz), RIVER_ROCK, i * 47 % 80 - 40, POOL + .46 + .10 * (i % 3), flat=1, faces=10, seed=200 + i, k=.2)
    for x, z, sx, sy, sz, dy in ((14.6, 82.6, 3.4, 2.2, 2.7, .25), (20.6, 82.8, 3.9, 2.4, 2.9, .10), (24.2, 84.0, 2.0, 1.6, 1.8, -.5), (29.0, 83.6, 4.2, 2.6, 3.0, .20), (33.4, 83.2, 2.9, 2.2, 2.4, .25), (17.6, 85.2, 2.2, 1.7, 1.9, -1.0), (22.4, 86.4, 2.6, 1.8, 2.1, -1.35), (12.4, 85.2, 2.4, 1.8, 2.0, -.9), (26.4, 86.0, 2.1, 1.6, 1.8, -1.3), (31.6, 86.2, 3.0, 2.0, 2.4, -.8), (36.6, 82.0, 3.1, 2.6, 2.7, .7)):
        B((x, z), (sx, sy, sz), GREY, (x * 37) % 90 - 45, POOL + dy, faces=11, k=.2)
    # west bank: broad ledges stepping down from the terrace's end, then the tight pile of grey boulders below the trail
    for pl_, tp in (([(-15.8, 55.6), (-12.2, 55.0), (-11.2, 58.6), (-12.2, 61.6), (-15.6, 61.4), (-17.0, 58.4)], (-14, 58.4, -4.55, 20, 7)), ([(-16.6, 60.8), (-12.7, 60.4), (-11.7, 63.0), (-12.4, 66.2), (-15.4, 66.6), (-17.4, 63.8)], (-14, 63.4, -6.45, 30, 8)),
                    ([(-16.4, 65.6), (-12.2, 64.9), (-10.6, 68.0), (-12.6, 71.4), (-15.8, 71.0)], (-13.6, 68, -8.45, 25, 7))): layered(pl_, tp, tp[2] - 4.2, GREY, sheets=((.95, 0), (9, .35)), steps=1)
    if stage is not None: stage.append(F.tops())
    from shapely.geometry import Polygon, Point
    r = np.random.default_rng(21); talus = Polygon([(-20.5, 60.5), (-17.4, 57.0), (-16.2, 61), (-15.6, 70.6), (-12.6, 72.0), (-12.4, 84), (-9.0, 85.4), (-10.0, 89), (-16.5, 90.5), (-20.6, 83), (-21.8, 70)]); pts = []
    for lo_, hi_, want in ((2.7, 3.7, 17), (1.8, 2.6, 46), (1.1, 1.7, 60)):                          # big ones first, the rest wedged between them
        for _ in range(3000):
            x, z = r.uniform(-22, -9), r.uniform(56, 91); q = r.uniform(lo_, hi_)
            if talus.contains(Point(x, z)) and all(math.hypot(x - a, z - b) > (q + c) * .385 for a, b, c in pts): pts.append((x, z, q)); want -= 1
            if want == 0: break
    for x, z, q in pts: B((x, z), (q * r.uniform(1.1, 1.35), q * r.uniform(.85, 1.0), q * r.uniform(.9, 1.05)), GREY, r.uniform(0, 180), float(ground(x, z)) + q * r.uniform(.20, .32), faces=10, k=.2, rough=.10, flat=.5)
    for i, c in enumerate(([(5.8, 47.0), (9.6, 46.4), (14.0, 47.2), (21.4, 45.6)], [(12.6, 41.8), (13.4, 45.4), (12.4, 50.6)], [(22.4, 40.4), (26.6, 40.8), (31.6, 39.6)], [(-10.0, 57.6), (-6.4, 57.0), (-1.2, 58.2), (1, 57)], [(-4.6, 51.8), (-5.4, 57.0), (-4.4, 62.2)],
                           [(3.0, 68.2), (2.6, 73.0), (4.4, 77.6), (3.8, 83.6)], [(1.2, 52.6), (4.0, 51.6), (7.0, 51.8)])): F.crack(c, width=.10, depth=.6, seed=i * 9.1)
    # --- the shallow river above: low flat backs just out of the water
    for x, z, sx, sz, up, yaw in ((4.6, 34.6, 4.0, 2.6, .30, 20), (3.4, 39.2, 3.4, 2.4, .28, -15), (18.7, 33.2, 4.6, 2.7, .30, 12), (13.6, 31.0, 5.2, 3.0, .26, -8), (24.2, 30.6, 4.4, 2.8, .28, 25), (30.4, 29.8, 4.6, 2.6, .30, -20), (7.6, 27.4, 4.4, 2.6, .24, 30),
                                  (17.4, 26.2, 5.4, 2.8, .26, -14), (26.8, 23.4, 4.8, 2.7, .24, 10), (11.4, 21.6, 4.6, 2.5, .22, -26), (33.2, 25.4, 3.8, 2.3, .30, 35), (20.6, 18.6, 4.4, 2.4, .20, 18), (6.4, 16.4, 3.8, 2.2, .22, -10), (28.8, 15.0, 4.2, 2.4, .22, -30),
                                  (14.2, 12.0, 4.0, 2.2, .18, 8), (23.6, 8.6, 3.8, 2.2, .18, 24), (8.8, 6.4, 3.0, 1.8, .16, -18), (31.4, 5.4, 3.2, 2.0, .22, 14), (17.6, .6, 3.0, 1.9, .15, 30), (26.4, -5.6, 3.2, 2.0, .18, -12)):
        y = float(river_y(z)) + up; B((x, z), (sx, 1.5, sz), RIVER_ROCK, yaw, y, flat=1, faces=9, k=.22, rough=.08, seed=int(x * 10 + z))
    # --- the lower pool: boulders along both banks, a few midstream
    for x, z, s in ((-3.4, 92.6, 2.4), (-5.2, 96.8, 2.9), (-4.0, 101.4, 2.0), (-6.0, 105.6, 2.6), (-3.2, 109.4, 1.8), (-5.4, 113.8, 2.3), (-3.6, 119.6, 2.7), (-5.0, 124.8, 2.0), (-3.4, 130.2, 2.4), (15.6, 92.8, 2.6), (18.4, 96.0, 2.2), (17.2, 100.6, 2.9), (15.4, 105.2, 2.1),
                    (16.6, 110.4, 2.6), (14.8, 115.6, 2.0), (15.8, 121.2, 2.8), (14.2, 127.0, 2.2), (15.0, 132.4, 2.5), (5.6, 93.4, 1.9), (9.6, 98.8, 1.7), (2.0, 104.6, 1.8), (8.4, 112.2, 2.1), (4.4, 122.4, 1.9), (.6, 97.6, 1.6)):
        lv = float(np.interp(z, *zip(*LOWER))); y = max(lv + .35, float(ground(x, z)) + .3) if -3 < x < 14.5 else max(lv + .5, min(float(ground(x, z)) + .8, lv + 1.5))
        B((x, z), (s * 1.3, s * .85, s), GREY, (z * 53) % 180, y, faces=12)
    return F


# ---------------------------------------------------------------- the painting
def hexc(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
PAINT = {TAN: ("cdb593", "a58468"), BLOCK: ("cf9a70", "a86f50"), BOULDER: ("c4a98c", "947360"), GREY: ("b1a294", "857468"), RIVER_ROCK: ("bfa88b", "8d7564"), WET: ("7f7069", "574b4c")}
PLUM, DARKWET, MOSS = hexc("4b3a47"), hexc("3f3a40"), hexc("7c8a4e")

def noise(P, f, o=0.0): return np.array([vnoise(x * f + o, y * f, z * f) for x, y, z in P])

def paint(F, V, N, src, wetness):
    """Colour per corner: tops warm and light, sides deeper, hollows plum, wet stone dark; plus a little life from stone to stone."""
    P = V[src]; ids = F.ids(P + N * .02); col = np.empty((len(P), 3)); up = np.clip(N[:, 1], -1, 1)
    r = np.random.default_rng(5); shift = 1 + r.normal(0, .045, (len(F.solids) + 1, 1)) + r.normal(0, .015, (len(F.solids) + 1, 3))
    for i in np.unique(ids):
        q = ids == i; top, side = (hexc(c) for c in PAINT[F.solids[i]["paint"] if i >= 0 else GREY])
        k = step(.15, .85, up[q])[:, None]; col[q] = (side * (1 - k) + top * k) * shift[i]
    # light that reaches a point: five looks outward along the normal and up
    occ = np.zeros(len(P))
    for d, w in ((.25, .34), (.6, .26), (1.2, .22), (2.2, .18)): occ += w * np.clip(1 - F.dist(P + (N * .75 + np.array((0, .45, 0))) * d) / (d * .86), 0, 1)
    ao = np.clip(1 - 1.05 * occ, 0, 1)[:, None]
    wet = wetness(P)[:, None]
    dark = np.array([F.solids[i]["paint"] == WET for i in ids])[:, None]
    col = col * (1 - wet * .62 * ~dark) + DARKWET * wet * .62 * ~dark
    col = col * (1 - wet * .35 * dark) + DARKWET * wet * .35 * dark
    m = step(.60, .74, noise(P, .55, 9))[:, None] * step(.55, .9, up)[:, None] * step(.25, .6, 1 - ao)   # moss where it is sheltered and level
    col = col * (1 - m * .55) + MOSS * m * .55
    col = PLUM * .55 * (1 - ao) + col * ao + col * (1 - ao) * .38
    return np.clip(np.concatenate([col, wet], 1), 0, 1)

def write_glb(path, nodes):
    """nodes: (name, dict(pos, nrm, col, uv, uv2, idx)) or (name, (x, y, z)) for a marker"""
    import struct
    bin_, views, accs, meshes, out = bytearray(), [], [], [], []
    def add(a, target, comp, typ, norm=False, box=False):
        a = np.ascontiguousarray(a); views.append(dict(buffer=0, byteOffset=len(bin_), byteLength=a.nbytes, target=target)); bin_.extend(a.tobytes()); bin_.extend(b"\0" * (-len(bin_) % 4))
        q = dict(bufferView=len(views) - 1, componentType=comp, count=len(a), type=typ)
        if norm: q["normalized"] = True
        if box: q["min"], q["max"] = a.min(0).astype(float).tolist(), a.max(0).astype(float).tolist()
        accs.append(q); return len(accs) - 1
    for name, m in nodes:
        if not isinstance(m, dict): out.append(dict(name=name, translation=[float(v) for v in m])); continue
        at = dict(POSITION=add(m["pos"].astype("<f4"), 34962, 5126, "VEC3", box=True))
        if "nrm" in m: at["NORMAL"] = add(m["nrm"].astype("<f4"), 34962, 5126, "VEC3")
        if "col" in m: at["COLOR_0"] = add(np.rint(np.clip(m["col"], 0, 1) * 255).astype("u1"), 34962, 5121, "VEC4", True)
        if "uv" in m: at["TEXCOORD_0"] = add(m["uv"].astype("<f4"), 34962, 5126, "VEC2")
        if "uv2" in m: at["TEXCOORD_1"] = add(m["uv2"].astype("<f4"), 34962, 5126, "VEC2")
        i = m["idx"].reshape(-1); pr = dict(attributes=at, indices=add(i.astype("<u4") if len(m["pos"]) > 65535 else i.astype("<u2"), 34963, 5125 if len(m["pos"]) > 65535 else 5123, "SCALAR"))
        if "nrm" in m: pr["material"] = 0
        meshes.append(dict(name=name, primitives=[pr])); out.append(dict(name=name, mesh=len(meshes) - 1))
    doc = dict(asset=dict(version="2.0", generator="assets-src/landmarks/falls_2026.py"), scene=0, scenes=[dict(nodes=list(range(len(out))))], nodes=out, meshes=meshes,
               materials=[dict(name="falls_painted", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.9))], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(bin_))])
    js = json.dumps(doc, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    Path(path).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bin_)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bin_), 0x4E4942) + bytes(bin_))

# ---------------------------------------------------------------- the land around it
BOX = ((-62, 62, -40, 40), (-33, 13, 40, 50), (-33, 10, 50, 72))   # the model's ground in its own frame: the old park's rectangle plus the falls upriver of it (stops short of the trail)
def inside(lx, lz, m=0.0): return np.any([(lx >= a - m) & (lx <= b + m) & (lz >= c - m) & (lz <= d + m) for a, b, c, d in BOX], 0)
def rim(lx, lz):                                          # metres to the edge of that ground (inside > 0)
    from shapely.geometry import box as B; from shapely.ops import unary_union; from shapely import points, distance
    e = unary_union([B(a, c, b, d) for a, b, c, d in BOX]).exterior; return distance(points(np.c_[np.ravel(lx), np.ravel(lz)]), e).reshape(np.shape(lx))

def chain(pts, x, z):
    """nearest place on a polyline: (metres along, metres aside: + to the left hand walking along it)"""
    P = np.array(pts, float); x, z = np.asarray(x, float), np.asarray(z, float); best = np.full(x.shape, 1e9); s = np.zeros(x.shape); u = np.zeros(x.shape); at = 0.0
    for a, b in zip(P, P[1:]):
        d = b - a; L = max(np.hypot(*d), 1e-6); t = np.clip(((x - a[0]) * d[0] + (z - a[1]) * d[1]) / L ** 2, 0, 1); ex, ez = x - a[0] - d[0] * t, z - a[1] - d[1] * t; q = np.hypot(ex, ez); m = q < best
        best = np.where(m, q, best); s = np.where(m, at + t * L, s); u = np.where(m, np.where(ex * d[1] - ez * d[0] >= 0, q, -q), u); at += L
    return s, u, best

TIERS = json.loads((ROOT / "game/data/falls_district.json").read_text())["tiers"]
def carve(lx, lz, y):                                     # flat benches for the paths: ground is only ever taken away (falls_district.gd lays the slabs)
    for c in TIERS["carve"]:
        if c.get("fit"): continue                             # shape() fits the ground to these
        P = np.array(c["pts"], float); s, _, q = chain(P[:, :2], lx, lz); at = np.r_[0, np.cumsum(np.hypot(*np.diff(P[:, :2], axis=0).T))]
        h = np.interp(s, at, P[:, 2]) + OY - c["drop"]; y = np.where(q <= c["hw"], np.minimum(y, h), y)
    return y

LOW_LINE = ((24, 80), (14, 86.5), (7, 92), (4.6, 100), (3.2, 112), (3.0, 120.5), (2.1, 130), (2.4, 145))
def low_y(z): return np.interp(z, *zip(*LOWER))
PLAZA, PLAZA_R, PLAZA_IN, PLAZA_Y = (53.2, 76.5), 12.5, 7.6, .69        # the round overlook at the bridge's east end (its deck lands at y .69)
OLD_WALL = ((44.4, 41.9), (42.1, 44.6), (39.6, 47.5), (37.5, 50.0), (35.7, 52.1)); OLD_TOP = .55
def land(x, z):
    """The ground under everything: the City's heights, with the river's real bed cut into them."""
    y = ground(x, z); base = y.copy()
    q = np.hypot(x - PLAZA[0], z - PLAZA[1]); k = step(PLAZA_R - 1.7, PLAZA_R - 2.9, q) * step(66, 57, x); y = y * (1 - k) + np.maximum(y, PLAZA_Y - .10) * k      # level lawn and paving up to the plaza's own wall
    d = np.minimum(np.minimum(x + 5.0, .4 - x), np.minimum(z - 41.4, 52.6 - z)); k = step(-.3, .9, d); y = np.minimum(y, y * (1 - k) + (np.interp(z, (43.4, 46.4, 50.2, 52), (-2.6, -2.95, -5.0, -5.2)) - .7) * k)      # where a side stream leaves the river for the west terrace
    s, u, q = chain(OLD_WALL, x, z); k = step(.25, 1.1, u) * step(6.5, 3.0, q) * step(-.1, 1.2, s); y = np.maximum(y, y * (1 - k) + (OLD_TOP - .15) * k)                           # earth behind the old wall
    from shapely.geometry import Polygon; from shapely import points, distance, contains
    pool = Polygon([(9.0, 60.5), (14, 59.2), (24, 60.5), (32, 63), (35.4, 67), (36.2, 74), (35.6, 79.5), (28, 84), (18, 85), (11.5, 84), (9.5, 79), (8.4, 68)]); pt = points(np.c_[np.ravel(x), np.ravel(z)])
    d = distance(pt, pool.exterior).reshape(np.shape(x)); d = np.where(contains(pool, pt).reshape(np.shape(x)), d, -d)
    y = np.where(d > -2.5, np.minimum(y, y * (1 - step(-2.5, 1.6, d)) + (POOL - 2.0) * step(-2.5, 1.6, d)), y)
    s, u, q = chain(LOW_LINE, x, z); half = 9.2 + .8 * np.sin(s * .17); k = step(half + 2.6, half - 3.4, q) * step(83.2, 85.6, z)     # the lower pool's channel, deep right at the foot of the tables
    y = np.minimum(y, y * (1 - k) + (low_y(z) - 1.75 + .25 * np.sin(s * .31 + u * .4)) * k)
    lx, lz = to_local(np.stack([x, y, z], -1))[..., 0], to_local(np.stack([x, y, z], -1))[..., 2]
    e = step(0.0, 2.4, rim(lx, lz)) * inside(lx, lz); return base * (1 - e) + y * e

# the flagstone terrace beside the bridge's west end (Bennett's photo V11), in the frame: a circle that opens to the end of the deck
WT, WT_R, WT_Y = (55.25, 5.66), 4.2, 4.30                     # centre, radius, world height
WT_A, WT_B, WT_C = tuple(LB.at(LB.WEST, 1.85)[[0, 2]]), (57.45, 14.85), tuple(LB.at(LB.WEST - .075, 2.14)[[0, 2]])      # the deck's corner, the path's edge, a place along the deck
WT_ALONG = (.6910, .7228)
def terrace_y(lx, lz): return WT_Y + .39 * np.clip(((np.asarray(lx) - WT[0]) * WT_ALONG[0] + (np.asarray(lz) - WT[1]) * WT_ALONG[1] - 1) / 4, 0, 1)
def terrace_poly():
    from shapely.geometry import Point, MultiPoint
    return Point(*WT).buffer(WT_R, 24).union(MultiPoint([WT_A, WT_B, WT_C])).convex_hull
def terrace_parts():                                      # cut where its slope changes, so each part is flat
    from shapely.geometry import Polygon
    A, N = np.array(WT_ALONG), np.array((-WT_ALONG[1], WT_ALONG[0])); c = np.array(WT); band = lambda a, b: Polygon([c + A * a - N * 20, c + A * b - N * 20, c + A * b + N * 20, c + A * a + N * 20])
    return [p for p in (terrace_poly().intersection(band(a, b)) for a, b in ((-20, 1), (1, 5), (5, 20))) if not p.is_empty]
def terrace_edge(uphill):                                 # the rim in the frame: the bed's wall on the hill side, the low wall with the rail on the river side
    arc = lambda a, b, n: [(WT[0] + WT_R * math.cos(math.radians(t)), WT[1] + WT_R * math.sin(math.radians(t))) for t in np.linspace(a, b, n)]
    return arc(-48, 12.9, 8) + [(WT_B[0] - .06, WT_B[1] - .3)] if uphill else arc(-48, -196.5, 16) + [WT_C]
def signed(pg, lx, lz):
    from shapely import points, distance, contains
    p = points(np.c_[np.ravel(lx), np.ravel(lz)]); d = distance(p, pg.exterior); return np.where(contains(pg, p), d, -d).reshape(np.shape(lx))

def shape(lx, lz, y):
    """The ground fitted to what is built on it: level under the paths and the west terrace, clear of the bridge's underside."""
    base = y.copy()
    for c in TIERS["carve"]:
        if not c.get("fit"): continue
        P = np.array(c["pts"], float); s, _, q = chain(P[:, :2], lx, lz); at = np.r_[0, np.cumsum(np.hypot(*np.diff(P[:, :2], axis=0).T))]
        k = step(c["hw"] + 3.2, c["hw"] + .5, q); y = y * (1 - k) + (np.interp(s, at, P[:, 2]) + OY - c["drop"]) * k
    d = signed(terrace_poly(), lx, lz); h = terrace_y(lx, lz) - .10; k = np.where(y > h, step(-1.75, -.35, d), step(-.05, 1.0, d)); y = y * (1 - k) + h * k
    a = np.arctan2(lx - LB.CENTER[0], LB.CENTER[1] - lz); s = np.abs(np.hypot(lx - LB.CENTER[0], LB.CENTER[1] - lz) - LB.R); low = np.vectorize(LB.deck_y)(a) + OY - .62 + np.maximum(s - 2.5, 0) * .9
    y = np.where((a > LB.EAST - .01) & (a < LB.WEST - .004), np.minimum(y, low), y)
    e = step(0.0, 2.0, rim(lx, lz)) * inside(lx, lz); return base * (1 - e) + y * e

def on_show(x, z):
    from shapely.geometry import Polygon; from shapely import points, contains
    pg = Polygon([(p[0] - .3, p[1]) for p in WEST if p[1] > 20] + [(-9.5, 49.6), (-13.2, 53.4), (-17.0, 56.2), (-18.0, 60), (-17.8, 66), (-16.4, 71.6), (-13.8, 74), (-13.4, 84.6), (-8, 86.4), (10, 86.4), (12, 88), (30, 88), (37.4, 84.4), (37.6, 77), (36.6, 70), (36.6, 64), (40.2, 60), (42.6, 57), (42.8, 51.6), (39.8, 48)] + [p for p in EAST[::-1] if p[1] > 20])
    return contains(pg, points(np.c_[np.ravel(x), np.ravel(z)])).reshape(np.shape(x))

def terrain(F, tops, budget=11000):
    """The ground mesh: fine where the land bends or the paint changes, coarse where nothing happens. Sinks under the stones."""
    from scipy.spatial import Delaunay
    from scipy.interpolate import LinearNDInterpolator
    from scipy.ndimage import minimum_filter
    gx, gz = np.meshgrid(np.arange(-68, 69.), np.arange(-46, 79.)); core = inside(gx, gz); ok = inside(gx, gz, 6)
    wx, wz = to_world(gx, gz); y = shape(gx, gz, carve(gx, gz, land(wx, wz)))
    T = np.where(np.isnan(tops), 1e3, tops); T = minimum_filter(T, size=int(2.2 / F.h) | 1)        # where stone covers a whole neighbourhood the ground may drop away beneath it
    i, j = np.rint((wx - F.o[0]) / F.h).astype(int), np.rint((wz - F.o[2]) / F.h).astype(int); m = (i >= 0) & (j >= 0) & (i < T.shape[0]) & (j < T.shape[1]); under = np.full(gx.shape, 1e3); under[m] = T[i[m], j[m]]
    e = rim(gx, gz); y = np.where((under < 900) & core & (e > .5) & on_show(wx, wz), np.minimum(y, under - .55), y)
    wade = core & (e > .5) & on_show(wx, wz) & ((wz < 41) | (wx < -3.8) & (wz < 47.7)); y = np.where(wade, np.maximum(y, river_y(wz) - 1.1), y)      # people wade above the falls: nowhere is the river deeper than their chest, and no hole opens beside a stone's flank
    o = wx - np.interp(wz, *zip(*[(b, a) for a, b in EAST])); k = step(29, 33, wz) * step(48, 45, wz) * step(0, .9, e) * step(.2, .9, o)
    y = np.where(core, np.maximum(y, y * (1 - k) + (river_y(wz) + .24 - np.maximum(o - 2.4, 0)) * k), y)      # a bank holds the river above the falls in the east: the City's ground there lies 2.5 m under the water
    y = np.where(core, y, ground(wx, wz) - .03 * np.minimum(e, 1) - .12 * step(1, 6, e))      # the game cuts a ragged hole for this model: 6 m of ground lie just under its edge, so no gap shows, near or far
    border = core & (e < .01); pick = border | (ok & (gx % 6 == 2) & (gz % 6 == 2)) | (ok & ~inside(gx, gz, 5.5) & ((gx + gz) % 3 == 0)); C = ground_paint(wx, y, wz)
    P = np.c_[gx.ravel(), gz.ravel()]; Q = np.c_[y.ravel(), 3.2 * C.reshape(-1, C.shape[-1])]; okr = ok.ravel(); pk = pick.ravel()
    for tol in (.6, .4, .3, .22, .16, .12, .10, .08, .07, .06, .05):
        for _ in range(2):
            D = Delaunay(P[pk]); err = np.abs(LinearNDInterpolator(D, Q[pk])(P) - Q); err[:, 1:] *= .45; err = np.nan_to_num(err.max(1)); err[~okr | pk] = 0; err[~core.ravel() & (e.ravel() > 1.5)] *= .4
            E = err.reshape(gx.shape); from scipy.ndimage import maximum_filter
            new = (E > tol) & (E == maximum_filter(E, 3)); pk |= new.ravel()
        if pk.sum() * 2 > budget: break
    D = Delaunay(P[pk]); t = D.simplices; c = P[pk][t].mean(1); t = t[inside(c[:, 0], c[:, 1], 6 - 1e-6)]
    a = P[pk]; e1, e2 = a[t[:, 1]] - a[t[:, 0]], a[t[:, 2]] - a[t[:, 0]]; ar = e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]; t = np.where(ar[:, None] > 0, t[:, [0, 2, 1]], t); t = t[np.abs(ar) > 1e-6]
    V = np.c_[a[:, 0], y.ravel()[pk] - OY, a[:, 1]]; g = np.gradient(y); n = np.stack([-g[1], np.ones_like(y), -g[0]], -1); n /= np.linalg.norm(n, axis=-1)[..., None]
    return V, n.reshape(-1, 3)[pk], C.reshape(-1, C.shape[-1])[pk], t, (gx, gz, y, ok)

TURF, CLAY, GRAVEL, SOIL, MUD = hexc("7d9a4a"), hexc("c19a72"), hexc("cdbb97"), hexc("8d7257"), hexc("5d5148")
def ground_paint(x, y, z):
    """rgb = bare earth, a = how much lawn grows on it (reedy_ground.gdshader lays the park's own grass there)"""
    g = np.gradient(y); slope = np.hypot(g[0], g[1]); n = lambda f, o: np.vectorize(lambda a, b: vnoise(a * f + o, 0.0, b * f))(x, z)
    big, small = n(.09, 3), n(.33, 8); lv = np.where(z < 50, river_y(z), np.where(z < 82, POOL, low_y(z))); up = y - lv
    earth = SOIL + (CLAY - SOIL) * step(.35, .75, big)[..., None]
    shore = step(2.6, .5, up + 1.1 * small)[..., None]; earth = earth * (1 - shore) + GRAVEL * shore; wet = step(.35, -.1, up)[..., None]; earth = earth * (1 - wet) + MUD * wet
    lawn = step(1.45, .85, slope + .35 * (small - .5)) * step(1.0, 2.4, up + .8 * small) ; ivy = step(.9, 1.3, slope) * step(.38, .56, big) * step(1.5, 3, up)
    earth = earth * (1 - .75 * ivy[..., None]) + hexc("5f7a45") * .75 * ivy[..., None]
    s, _, q = chain([(28.4 - 33, 27.6), (-4.7, 31.7), (-7, 39.6), (-10.7, 46.9), (-13.2, 50.3), (-20.9, 58.4), (-23.1, 62.6)], x, z); lawn = lawn * (1 - step(3.6, 2.2, q))
    return np.concatenate([earth, lawn[..., None]], -1)

# ---------------------------------------------------------------- what people built: laid stone, paving, railings, and the grass that grows in the joints
class Laid:
    """Small pieces in the rock's own vertex format (colour + wetness), so one material draws them together with the granite."""
    def __init__(self): self.p, self.n, self.c, self.t = [], [], [], []
    def add(self, P, N, C, T):
        k = len(self.p); self.p += [np.asarray(a, float) for a in P]; self.n += [np.asarray(a, float) / max(np.linalg.norm(a), 1e-9) for a in N]; self.c += [np.r_[np.asarray(a, float)[:3], 0.0] for a in C]; self.t += [(k + a, k + b, k + c) for a, b, c in T]
    def face(self, P, col, n=None):                          # flat, corners counter-clockwise from outside
        P = np.array(P, float); n = np.cross(P[1] - P[0], P[2] - P[0]) if n is None else n; self.add(P, [n] * len(P), [col] * len(P) if np.ndim(col[0]) == 0 else col, [(0, i, i + 1) for i in range(1, len(P) - 1)])
    def block(self, o, u, w, L, H, bev, col, sink=.0, groove=.58):   # one stone in a wall: u along, w outward; softly rounded, dark in the joint
        o, u, w = (np.asarray(a, float) for a in (o, u, w)); v = np.array((0., 1., 0.)); o = o + w * sink; at = lambda a, b, c: o + u * a + v * b + w * c
        P = [at(0, 0, -bev), at(L, 0, -bev), at(L, H, -bev), at(0, H, -bev), at(bev, bev, 0), at(L - bev, bev, 0), at(L - bev, H - bev, 0), at(bev, H - bev, 0)]
        N = [w - u - v * .8, w + u - v * .8, w + u + v, w - u + v, w * 3 - u - v * .6, w * 3 + u - v * .6, w * 3 + u + v, w * 3 - u + v]; c = np.asarray(col)
        T = [(4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4), (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7)]
        if np.dot(np.cross(u, v), w) < 0: T = [(a, c_, b) for a, b, c_ in T]
        self.add(P, N, [c * groove] * 4 + [c] * 4, T)
    def box(self, a, b, w, h, col, y_col=None):              # a straight bar from a to b (top centres), w wide, h deep, no end caps underneath
        a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; d /= np.linalg.norm(d); s = np.cross(d, (0, 1, 0)); s /= max(np.linalg.norm(s), 1e-9); s = s * w / 2; v = np.array((0, h, 0)); c = np.asarray(col)
        self.face([a - s, a + s, b + s, b - s], c); self.face([a + s, a + s - v, b + s - v, b + s], c * .84); self.face([b - s, b - s - v, a - s - v, a - s], c * .84); self.face([a - s - v, b - s - v, b + s - v, a + s - v], c * .6)
        self.face([a - s, a - s - v, a + s - v, a + s], c * .8); self.face([b + s, b + s - v, b - s - v, b - s], c * .8)
    def post(self, p, top, r, col, n=4):
        p = np.asarray(p, float); q = p.copy(); q[1] = top; ang = np.arange(n) / n * 2 * np.pi + np.pi / n; o = np.c_[np.cos(ang), 0 * ang, np.sin(ang)]
        for i in range(n): a, b = o[i] * r, o[(i + 1) % n] * r; self.face([p + b, p + a, q + a, q + b], np.asarray(col) * (.86 + .14 * (o[i][0] < 0)))
        self.face([q + o[i] * r for i in range(n)][::-1], col)
    def wall(self, path, top, course, length, col, side, seed=0, jitter=.03, bev=.05, down=.5, tint=.06, near=None, base=None, floor=None):
        """Courses of stones along a polyline, seen from its `side` (+1: the left hand walking along it), from `top` down to the ground in front."""
        P = np.array(path, float); r = np.random.default_rng(seed); at = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; pt = lambda s: np.array((np.interp(s, at, P[:, 0]), np.interp(s, at, P[:, 1])))
        for i in range(60):
            y1 = top - i * course; y0 = y1 - course; s = -r.uniform(0, length); hit = False
            while s < at[-1]:
                e = s + length * r.uniform(.65, 1.35); a, b = max(s, 0.0), min(e, at[-1]); s = e
                if b - a < .16: continue
                p, q = pt(a), pt(b); d = (q - p) / np.linalg.norm(q - p); out = np.array((d[1], -d[0])) * side; m = (p + q) / 2 + out * .4
                if y1 < (base if base is not None else min(float((floor or land)(*(m + out * k_)[:, None])[0]) for k_ in (0, .7, 1.4))) - down: continue
                hit = True; c = np.asarray(col) * (1 + r.normal(0, tint)) * (1 + r.normal(0, .012, 3)); mid = np.array((*(p + q) / 2, (y0 + y1) / 2))
                if near is not None: c = near(mid[0], mid[2], mid[1], c)
                self.block((p[0], y0, p[1]), (d[0], 0, d[1]), (out[0], 0, out[1]), np.linalg.norm(q - p), course, bev, c, r.uniform(-jitter, jitter))
            if not hit and i: break
            for g0, g1 in zip(at, at[1:]):
                if not hit: continue
                p, q = pt(g0), pt(g1); d = (q - p) / np.linalg.norm(q - p); o = -np.array((d[1], -d[0])) * side * (bev * .8 + jitter); m = ((p + q) / 2)
                if y1 < (base if base is not None else min(float((floor or land)(*(e_ - o * 6)[:, None])[0]) for e_ in (p, m, q))) - down: continue
                f = [(p[0] + o[0], y0, p[1] + o[1]), (q[0] + o[0], y0, q[1] + o[1]), (q[0] + o[0], y1, q[1] + o[1]), (p[0] + o[0], y1, p[1] + o[1])]; f = np.array(f); n_ = np.cross(f[1] - f[0], f[2] - f[0]); self.face(f if n_ @ (-o[0], 0, -o[1]) > 0 else f[::-1], np.asarray(col) * .42)
    def coping(self, path, y, w, h, length, col, seed=0, over=.0, side=1):
        P = np.array(path, float); r = np.random.default_rng(seed); at = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; n = max(1, round(at[-1] / length)); S_ = np.linspace(0, at[-1], n + 1)
        for a, b in zip(S_, S_[1:]):
            p, q = (np.array((np.interp(s, at, P[:, 0]), np.interp(s, at, P[:, 1]))) for s in (a + .015, b - .015)); d = (q - p) / np.linalg.norm(q - p); o = np.array((d[1], -d[0])) * side * over
            self.box((p[0] + o[0], y, p[1] + o[1]), (q[0] + o[0], y, q[1] + o[1]), w, h, np.asarray(col) * (1 + r.normal(0, .035)))
    def tuft(self, x, y, z, size, seed, low=("6f7a3e", "8d8a4c"), high=("dcc684", "c9b46c")):
        r = np.random.default_rng(seed)
        for i in range(int(r.integers(11, 16))):
            a = r.uniform(0, 2 * np.pi); o = np.array((math.cos(a), 0, math.sin(a))); s = np.array((-o[2], 0, o[0])) * size * r.uniform(.035, .06); b = np.array((x, y - .08, z)) + o * size * r.uniform(.02, .16); t = b + o * size * r.uniform(.12, .55) + np.array((0, size * r.uniform(.65, 1.1), 0)); c, h = hexc(low[i % 2]), hexc(high[i % 2])
            self.add([b - s, b + s, t], [(o[0] * .3, 1, o[2] * .3)] * 3, [c, c, h], [(0, 1, 2)]); self.add([b + s, b - s, t], [(o[0] * .3, 1, o[2] * .3)] * 3, [c * .9, c * .9, h * .95], [(0, 1, 2)])
    def mesh(self): return np.array(self.p), np.array(self.n), np.array(self.c), np.array(self.t)

def ring(deg, r): a = math.radians(deg); return PLAZA[0] - r * math.cos(a), PLAZA[1] + r * math.sin(a)        # 0 = west, 90 = south
BRICK, SALMON, PALE, PAVE, STEEL = hexc("9a6a55"), hexc("dd9c84"), hexc("dcd8cb"), hexc("d6cfba"), hexc("c3c8c8")
P0, P1, GATE = -64, 70, (43.2, 60.4)                          # the paved crescent, and the opening where the bridge deck comes in
SLATE = [hexc(c) for c in ("8f877d", "7d7a77", "9b9083", "74777b", "86807a", "a29687", "8a8d8f")]
def west_terrace(L, solid, floors, low):
    """Bennett's photo V11: flagstones of every shape, a low fieldstone wall with a black rail toward the river, a raised bed on the hill side."""
    from shapely.geometry import Polygon, LineString
    from shapely import constrained_delaunay_triangles as cut_up
    from scipy.spatial import Voronoi
    pg = terrace_poly(); r = np.random.default_rng(11); up = (0, 1, 0); at = lambda x, z, dy=0.0: (to_world(x, z)[0], float(terrace_y(x, z)) + dy, to_world(x, z)[1])
    def lay(poly, dy, col):
        for t in cut_up(poly).geoms: P = np.array([at(*q, dy) for q in list(t.exterior.coords)[:3]]); n = np.cross(P[1] - P[0], P[2] - P[0]); L.face(P if n[1] > 0 else P[::-1], col, up)
    for q in terrace_parts(): lay(q, -.022, hexc("5b544d"))
    x0, z0, x1, z1 = pg.bounds; S_ = np.array([(x + r.uniform(-.42, .42), z + r.uniform(-.42, .42)) for x in np.arange(x0 - 2, x1 + 2, 1.08) for z in np.arange(z0 - 2, z1 + 2, 1.08)]); V_ = Voronoi(S_); inner = pg.buffer(-.03)
    for k in V_.point_region:
        q = V_.regions[k]
        if not q or -1 in q: continue
        c = Polygon(V_.vertices[q]).intersection(inner).buffer(-.030, join_style=2)
        if c.is_empty or c.geom_type != "Polygon" or c.area < .05: continue
        c = c.buffer(-.05).buffer(.05, 2); lay(c.simplify(.02), r.uniform(-.004, .006), SLATE[r.integers(len(SLATE))] * (1 + r.normal(0, .05))) if c.geom_type == "Polygon" and not c.is_empty else None
    W = lambda pts: [to_world(*q) for q in pts]; stone = hexc("a8967f")
    for uphill in (True, False):
        edge = terrace_edge(uphill); line = LineString(edge); path = W(edge); mid = np.array(to_world(*WT)); d = np.subtract(path[1], path[0]); side = 1 if np.dot((d[1], -d[0]), mid - path[0]) > 0 else -1
        if uphill:                                               # wall and planting bed
            n = len(path); part = lambda a, b: path[a:b]
            for a, b, h in ((0, 3, .46), (2, n, .82)): L.wall(part(a, b), WT_Y + h, .205, .50, stone, side, 31 + a, tint=.10, base=WT_Y - .1, down=.2, bev=.04); L.coping(part(a, b), WT_Y + h + .07, .46, .08, .8, hexc("b7a78f"), 33 + a, over=-.18, side=side)
            back = [np.array(p) + (np.array(p) - mid) / np.hypot(*(np.array(p) - mid)) * 1.5 for p in path[:-1]] + [np.array(path[-1]) + (np.array(path[-2]) - mid) / np.hypot(*(np.array(path[-2]) - mid)) * 1.5]
            for (p, q), (u, v), i in zip(zip(path, path[1:]), zip(back, back[1:]), range(n)):
                if i < 1: continue
                h = WT_Y + (.36 if i < 2 else .74); P = np.array([(p[0], h, p[1]), (q[0], h, q[1]), (v[0], h, v[1]), (u[0], h, u[1])]); f = np.cross(P[1] - P[0], P[2] - P[0]); L.face(P if f[1] > 0 else P[::-1], hexc("6f5744"), up); floors.append((Polygon([p, q, tuple(v), tuple(u)]), h)); solid.append((p, q, WT_Y - .4, h + .10, .40))
        else:
            inner_ = [to_world(*np.array(line.parallel_offset(.42, "left" if side < 0 else "right").interpolate(t, normalized=True).coords[0])) for t in np.linspace(0, 1, 24)]
            if min(np.hypot(*(np.array(p) - mid)) for p in inner_) > WT_R: inner_ = [to_world(*np.array(line.parallel_offset(.42, "right" if side < 0 else "left").interpolate(t, normalized=True).coords[0])) for t in np.linspace(0, 1, 24)]
            if np.hypot(*np.subtract(inner_[0], path[0])) > 1: inner_ = inner_[::-1]
            L.wall(path, WT_Y + .40, .27, .62, stone, -side, 41, tint=.10, bev=.05, down=.3, floor=low); L.wall(inner_, WT_Y + .40, .205, .50, stone, side, 42, tint=.10, bev=.04, base=WT_Y - .05, down=.1)
            mid_ = [tuple((np.array(a) + np.array(b)) / 2) for a, b in zip([to_world(*line.interpolate(t, normalized=True).coords[0]) for t in np.linspace(0, 1, 24)], inner_)]; L.coping(mid_, WT_Y + .48, .54, .10, .85, hexc("b7a78f"), 43)
            iron = hexc("2b2b2d"); tall = WT_Y + 1.32; k = LineString(mid_); m = round(k.length / 1.9); T_ = [k.interpolate(i / m, normalized=True).coords[0] for i in range(m + 1)]
            for p in T_: L.post((p[0], WT_Y + .46, p[1]), tall, .032, iron, 5)
            for p, q in zip(mid_, mid_[1:]): L.box((p[0], tall + .03, p[1]), (q[0], tall + .03, q[1]), .06, .045, iron); L.box((p[0], WT_Y + .92, p[1]), (q[0], WT_Y + .92, q[1]), .035, .03, iron); solid.append((p, q, WT_Y - 1.6, WT_Y + 1.35, .5))
    floors += [(Polygon(W(list(q.exterior.coords))), None) for q in terrace_parts()]

def built(top):
    """All of it as (mesh, solid, floors); solid: walls and rails to bump into, (p, q, y0, y1, width) in the world; floors: (polygon in the world, height or None = the terrace's own slope)"""
    from shapely.geometry import Polygon
    L = Laid(); solid, floors = [], []; r = np.random.default_rng(3); west_terrace(L, solid, floors, top)
    # --- the old mill wall with its round drain
    d = np.array(OLD_WALL[-1]) - np.array(OLD_WALL[-2]); d /= np.hypot(*d); n = np.array((-d[1], d[0])); e = np.array(OLD_WALL[-1])          # the wall's blunt end looks down the river to the bridge
    c = np.array((e[0] - n[0] * 0, OLD_TOP - 1.75, e[1])); hw = 1.7; drain = (e + d * .0, OLD_TOP - 1.7)
    def salmon(x, z, y, c_): k = float(step(1.35, .8, math.hypot((x - drain[0][0]) * n[0] + (z - drain[0][1]) * n[1] + .1, (y - drain[1] - .15) * .9))) * (abs((x - e[0]) * d[0] + (z - e[1]) * d[1]) < .5); return c_ * (1 - k * .85) + SALMON * k * .85
    L.wall(OLD_WALL, OLD_TOP, .36, .98, BRICK, 1 if np.dot((d[1], -d[0]), (-1, 0)) > 0 else -1, 4, tint=.085, floor=top)
    a, b = e - n * hw + d * .35, e + n * hw + d * .35
    sd = 1 if np.dot((np.array((b - a)[1::-1]) * (1, -1)), d) > 0 else -1
    L.wall((a, b), OLD_TOP, .36, .92, BRICK, sd, 8, tint=.08, near=salmon, floor=top)
    for p, q in ((a - d * 2.2, a), (b, b - d * 2.2)): L.wall((p, q), OLD_TOP, .36, .95, BRICK, sd, 9, tint=.08, floor=top)
    solid += [(p, q, -9.0, OLD_TOP + .2, .8) for p, q in zip(OLD_WALL, OLD_WALL[1:])] + [(tuple(e - n * hw - d * .75), tuple(e + n * hw - d * .75), -9.0, OLD_TOP + .24, 2.2)]
    L.coping((np.array(OLD_WALL[0]), *map(np.array, OLD_WALL[1:-1]), e - d * .9), OLD_TOP + .20, .82, .22, 1.15, hexc("b9a58e"), 5); L.coping((a - n * .15 - d * .3, b + n * .15 - d * .3), OLD_TOP + .24, 1.5, .26, 1.3, hexc("b9a58e"), 6)
    cx, cz = (e + d * .36); up = np.array((0., 1., 0.)); u3, d3 = np.array((n[0], 0, n[1])), np.array((d[0], 0, d[1])); o = np.array((cx, drain[1], cz)); R = .56; N = 14
    if np.dot(np.cross(u3, up), d3) < 0: u3 = -u3
    L.face([o + d3 * .05 + (u3 * math.cos(t) + up * math.sin(t)) * R for t in np.arange(20) / 20 * 2 * math.pi], hexc("2b2329"), d3); L.face([o + d3 * .045 + u3 * x + up * y for x, y in ((-.17, -1.25), (.17, -1.25), (.17, -.4), (-.17, -.4))], hexc("2b2329"), d3)
    for i in range(N):
        t0, t1 = 2 * math.pi * i / N + .03, 2 * math.pi * (i + 1) / N - .03; q = lambda t, R_, k: o + (u3 * math.cos(t) + up * math.sin(t)) * R_ + d3 * k; c_ = hexc("b5988a") * (1 + r.normal(0, .05))
        L.face([q(t0, R, .13), q(t0, R + .26, .13), q(t1, R + .26, .13), q(t1, R, .13)], c_, d3); L.face([q(t0, R, .04), q(t0, R, .13), q(t1, R, .13), q(t1, R, .04)], c_ * .6); L.face([q(t0, R + .26, .13), q(t0, R + .26, .0), q(t1, R + .26, .0), q(t1, R + .26, .13)], c_ * .75)
    # --- the round overlook: paving in rings, a pale wall and arched brackets under its rim, a stone bench along the lawn
    rings = (PLAZA_IN, 9.0, 10.3, 11.5, PLAZA_R); seg = 2.4
    for j, (r0, r1) in enumerate(zip(rings, rings[1:])):
        m = round(math.radians(P1 - P0) * (r0 + r1) / 2 / (1.55 + .1 * j)); A = np.linspace(P0, P1, m + 1)
        for a0, a1 in zip(A, A[1:]):
            c_ = PAVE * (1 + r.normal(0, .022)) * ((.93, .93, .96) if j in (0, 3) else (1, 1, 1)); g = .018; q = [ring(a0 + math.degrees(g / r0), r0 + g), ring(a1 - math.degrees(g / r0), r0 + g), ring(a1 - math.degrees(g / r1), r1 - g), ring(a0 + math.degrees(g / r1), r1 - g)]
            L.face([(x, PLAZA_Y, z) for x, z in q], c_, (0, 1, 0)) if np.cross(np.r_[np.subtract(q[1], q[0]), 0], np.r_[np.subtract(q[2], q[0]), 0])[2] < 0 else L.face([(x, PLAZA_Y, z) for x, z in q[::-1]], c_, (0, 1, 0))
    A = np.linspace(P0, P1, 37); under = PLAZA_Y - .42; Rw = PLAZA_R - 1.55
    for a0, a1 in zip(A, A[1:]):
        (x0, z0), (x1, z1), (u0, w0), (u1, w1) = ring(a0, PLAZA_R), ring(a1, PLAZA_R), ring(a0, Rw), ring(a1, Rw); am = math.radians((a0 + a1) / 2); out = np.array((-math.cos(am), 0, math.sin(am)))
        for P_, c_, n_ in (([(x0, under, z0), (x1, under, z1), (x1, PLAZA_Y, z1), (x0, PLAZA_Y, z0)], PALE, out), ([(x1, under, z1), (x0, under, z0), (u0, under, w0), (u1, under, w1)], PALE * .62, (0, -1, 0)), ([(x0, PLAZA_Y - .012, z0), (x1, PLAZA_Y - .012, z1), ring(a1, PLAZA_IN)[:1] + (PLAZA_Y - .012,) + ring(a1, PLAZA_IN)[1:], ring(a0, PLAZA_IN)[:1] + (PLAZA_Y - .012,) + ring(a0, PLAZA_IN)[1:]], PAVE * .72, (0, 1, 0))):
            P_ = np.array(P_, float); L.face(P_ if np.dot(np.cross(P_[1] - P_[0], P_[2] - P_[0]), n_) > 0 else P_[::-1], c_, np.array(n_, float))
        g = min(float(land(*np.array(ring(a, Rw + .5))[:, None])[0]) for a in (a0, a1)) - .5; solid.append((ring(a0, Rw - .3), ring(a1, Rw - .3), g, under, .6)); floors.append((Polygon([ring(a0, PLAZA_IN), ring(a0, PLAZA_R), ring(a1, PLAZA_R), ring(a1, PLAZA_IN)]), PLAZA_Y))
        if g < under - .3: P_ = np.array([(u0, g, w0), (u1, g, w1), (u1, under, w1), (u0, under, w0)]); w_c = hexc("a79c8c"); col = [w_c * .80, w_c * .80, w_c, w_c]; f = np.dot(np.cross(P_[1] - P_[0], P_[2] - P_[0]), out) > 0; L.face(P_ if f else P_[::-1], col if f else col[::-1], out)
    for a in np.arange(P0 + 6, P1 - 2, 11.5):                                                       # arched brackets
        am = math.radians(a); out = np.array((-math.cos(am), 0, math.sin(am))); tn = np.cross(out, up); base = np.array((*ring(a, Rw), 0.))[[0, 2, 1]]; hgt = min(1.9, under - float(land(*np.array(ring(a, Rw + .6))[:, None])[0]))
        if hgt < .7: continue
        cv = [(1.42 * (1 - math.cos(t)), -hgt + hgt * math.sin(t)) for t in np.linspace(0, math.pi / 2, 7)]; w = .15
        for sg in (1, -1):
            P_ = [base + up * under + tn * w * sg] + [base + up * (under + y) + out * x + tn * w * sg for x, y in cv]; L.face(P_ if np.dot(np.cross(P_[1] - P_[0], P_[2] - P_[0]), tn * sg) > 0 else P_[::-1], PALE * .95, tn * sg)
        for (x0, y0), (x1, y1) in zip(cv, cv[1:]):
            P_ = np.array([base + up * (under + y) + out * x + tn * w * k for x, y, k in ((x0, y0, 1), (x0, y0, -1), (x1, y1, -1), (x1, y1, 1))]); n_ = np.cross(P_[1] - P_[0], P_[2] - P_[0]); L.face(P_ if np.dot(n_, out - up) > 0 else P_[::-1], PALE * .8)
    # rail along the drop, open where the bridge comes in
    for f0, f1 in ((P0, GATE[0]), (GATE[1], P1)):
        m = max(1, round(math.radians(f1 - f0) * PLAZA_R / 1.7)); A = np.linspace(f0, f1, m + 1); Rr = PLAZA_R - .16
        for a in A: x, z = ring(a, Rr); L.post((x, PLAZA_Y, z), PLAZA_Y + 1.10, .055, STEEL)
        for a0, a1 in zip(A, A[1:]):
            (x0, z0), (x1, z1) = ring(a0, Rr), ring(a1, Rr); L.box((x0, PLAZA_Y + 1.16, z0), (x1, PLAZA_Y + 1.16, z1), .12, .07, STEEL * 1.06)
            for h in (.20, .42, .64, .86): L.box((x0, PLAZA_Y + h, z0), (x1, PLAZA_Y + h, z1), .035, .035, STEEL * .9)
            solid.append(((x0, z0), (x1, z1), PLAZA_Y - .3, PLAZA_Y + 1.25, .14))
    # the bridge ends straight and the rim is round: a sill closes the wedge between them, and a last piece of rail the opening beside it
    deck = lambda s, b: np.array(to_world(*LB.at(LB.EAST + b / LB.R, s)[[0, 2]])); brim = lambda s: np.array(PLAZA) + (deck(s, 0) - PLAZA) * (PLAZA_R - .03) / np.hypot(*(deck(s, 0) - PLAZA)); S = np.linspace(-.45, 2.16, 7)
    for s0, s1 in zip(S, S[1:]):
        q = [brim(s0), deck(s0, .04), deck(s1, .04), brim(s1)]; L.face([(x, PLAZA_Y, z) for x, z in q[::-1]], PAVE * .93, (0, 1, 0)); L.face([(x, under, z) for x, z in q], PALE * .62, (0, -1, 0)); floors.append((Polygon(q), PLAZA_Y))
    (x0, z0), (x1, z1) = brim(S[-1]), deck(S[-1], .04); L.face([(x1, under, z1), (x0, under, z0), (x0, PLAZA_Y, z0), (x1, PLAZA_Y, z1)], PALE)
    (x0, z0), (x1, z1) = ring(GATE[1], PLAZA_R - .16), deck(LB.RAIL_S, .12); L.box((x0, PLAZA_Y + 1.16, z0), (x1, PLAZA_Y + 1.16, z1), .12, .07, STEEL * 1.06); solid.append(((x0, z0), (x1, z1), PLAZA_Y - .3, PLAZA_Y + 1.25, .14))
    for h in (.20, .42, .64, .86): L.box((x0, PLAZA_Y + h, z0), (x1, PLAZA_Y + h, z1), .035, .035, STEEL * .9)
    bench = [ring(a, PLAZA_IN - .32) for a in np.linspace(-52, 30, 20)]; L.wall(bench, PLAZA_Y + .40, .22, .52, hexc("b8a894"), 1 if np.dot((np.subtract(bench[1], bench[0])[1], -np.subtract(bench[1], bench[0])[0]), np.subtract(bench[0], PLAZA)) > 0 else -1, 11, bev=.045, base=PLAZA_Y - .02, down=.1)
    L.coping(bench, PLAZA_Y + .50, .62, .12, 1.5, hexc("d8cdb8"), 12); solid += [(p, q, PLAZA_Y - .2, PLAZA_Y + .5, .6) for p, q in zip(bench, bench[1:])]
    # grass in the joints
    for i, (x, z, k) in enumerate(((9.0, 50.6, .8), (10.6, 51.0, .9), (12.4, 51.2, .7), (16.6, 50.7, .8), (18.4, 50.3, .7), (4.3, 56.6, .8), (5.4, 56.9, .6), (1.3, 49.9, .7), (.6, 52.0, .8), (7.4, 56.5, .7), (22.6, 45.4, .7), (28.2, 45.6, .7), (31.2, 43.8, .6), (-10.6, 53.4, .8), (-11.3, 59.4, .8), (-3.0, 51.6, .7), (6.6, 66.9, .7), (8.6, 72.0, .8), (12.2, 72.2, .7), (3.2, 70.9, .6),
                                   (-10.6, 74.6, .8), (-8.2, 74.8, .7), (-12.8, 66.0, .8), (-14.8, 60.8, .8), (9.7, 78.6, .8), (12.8, 81.8, .8), (24.0, 82.2, .7), (31.6, 82.4, .8), (35.6, 81.6, .8), (36.9, 66.0, .8), (36.6, 58.4, .8), (40.6, 58.4, .9), (38.6, 51.6, .8), (14.0, 60.6, .7), (13.0, 36.0, .7), (28.4, 34.0, .6), (-4.6, 88.6, .8), (18.6, 88.4, .8))): L.tuft(x, float(top([x], [z])[0]), z, k, 100 + i)
    return L, solid, floors

def bodies(rock, solid, floors):
    """One triangle mesh to stand on and bump into: the stones as they are drawn, so nobody's feet hang over them or sink in, and plain boxes for what people built."""
    P, T = [np.asarray(rock[0], float)], [np.asarray(rock[1])]; n = len(P[0])
    def add(p, t): nonlocal n; P.append(np.array(p, float)); T.append(np.array(t) + n); n += len(p)
    for a, b, y0, y1, w in solid:
        a, b = np.array(a, float), np.array(b, float); d = (b - a) / max(np.hypot(*(b - a)), 1e-6); o = np.array((-d[1], d[0])) * w / 2; a, b = a - d * .03, b + d * .03
        q = [(x, y, z) for y in (y0, y1) for x, z in (a - o, b - o, b + o, a + o)]; add(q, [(4, 7, 6), (4, 6, 5), (0, 1, 2), (0, 2, 3), (0, 4, 5), (0, 5, 1), (1, 5, 6), (1, 6, 2), (2, 6, 7), (2, 7, 3), (3, 7, 4), (3, 4, 0)])
    from shapely import constrained_delaunay_triangles as cut_up
    for pg, h in floors:
        for t in cut_up(pg).geoms:
            q = [(x, floor_y(h, x, z), z) for x, z in list(t.exterior.coords)[:3]]; f = np.cross(np.subtract(q[1], q[0]), np.subtract(q[2], q[0])); add(q if f[1] > 0 else q[::-1], [(0, 1, 2)])
    return np.concatenate(P), np.concatenate(T)
def floor_y(h, x, z):
    if h is not None: return h
    q = to_local(np.array((x, 0.0, z))); return float(terrace_y(q[0], q[2]))

FIELD = dict(x0=-62.0, z0=-40.0, step=.5, nx=249, nz=225); WATER_GRID = dict(x0=-62.0, z0=-50.0, step=.5, nx=249, nz=381)       # game/world/reedy_field.gd reads the same numbers from the file's head
TINT_GRID = dict(x0=-66.0, z0=-44.0, step=2.0, nx=67, nz=61)
def lawn_tint():
    """The game tints its grass from the aerial picture (terrain.gd aerial_color_map, lawn: 1 + (aerial / lawn colour - 1) * .45). The same tint for the lawn of this model:
    exactly the land's own at the rim, so no line shows there; further in it only spreads from rim to rim, because the picture shows trees and water there."""
    from PIL import Image; from scipy.sparse import lil_matrix; from scipy.sparse.linalg import spsolve
    lin = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4); base = ROOT / "game/data/aerial_2m_core"; m = json.loads(base.with_suffix(".json").read_text())
    im = lin(np.asarray(Image.open(base.with_suffix(".png")).convert("RGB"), float) / 255); v = (im[:-1:2, :-1:2] + im[1::2, :-1:2] + im[:-1:2, 1::2] + im[1::2, 1::2]) / 4      # one value for each 4 m corner of the land
    T = 1 + (v / lin(hexc("7c8a44")) - 1) * .45; g = TINT_GRID; x, z = np.meshgrid(g["x0"] + np.arange(g["nx"]) * g["step"], g["z0"] + np.arange(g["nz"]) * g["step"]); wx, wz = to_world(x, z)
    from scipy.ndimage import map_coordinates
    t = np.stack([map_coordinates(T[..., k], [(wz - m["top_left_z_m"]) / 4, (wx - m["top_left_x_m"]) / 4], order=1, mode="nearest") for k in range(3)], -1)
    free = (rim(x, z) > 2.5) & inside(x, z); idx = np.full(x.shape, -1); idx[free] = np.arange(free.sum()); A = lil_matrix((free.sum(),) * 2); b = np.zeros((free.sum(), 3))
    for j, i in zip(*np.nonzero(free)):
        k = idx[j, i]; A[k, k] = 4
        for q in ((j - 1, i), (j + 1, i), (j, i - 1), (j, i + 1)):
            if idx[q] >= 0: A[k, idx[q]] = -1
            else: b[k] += t[q]
    t[free] = np.stack([spsolve(A.tocsr(), b[:, k]) for k in range(3)], -1); return t

def field(lie, top, lv, F, floors):
    """What the game asks about every place, as float32 in the falls' own frame (NaN = nothing there): the ground, the top of what stands on it, on a longer grid the water's level, and on a coarse one the lawn's tint (r g b).
    Head: x0 z0 step nx nz of the first two, of the water and of the tint, how many boxes the model's ground has, then their x from, x to, z from, z to"""
    from shapely import points, contains
    grid = lambda g: np.meshgrid(g["x0"] + np.arange(g["nx"]) * g["step"], g["z0"] + np.arange(g["nz"]) * g["step"])
    x, z = grid(FIELD); wx, wz = to_world(x, z); g = lie(wx, wz); t = np.fmax(top(wx, wz), g); p = points(np.c_[wx.ravel(), wz.ravel()])
    for pg, h in floors:
        k = contains(pg, p).reshape(x.shape)
        if k.any(): y = np.full(x.shape, h) if h is not None else terrace_y(x, z); g = np.where(k, np.maximum(g, y), g); t = np.where(k, np.maximum(t, y), t)
    ok = inside(x, z, 1e-6); g, t = (np.where(ok, a - OY, np.nan) for a in (g, t))
    wx, wz = to_world(*grid(WATER_GRID)); i, j = np.rint((wx - F.o[0]) / F.h).astype(int), np.rint((wz - F.o[2]) / F.h).astype(int); m = (i >= 0) & (j >= 0) & (i < lv.shape[0]) & (j < lv.shape[1]); w = np.full(wx.shape, np.nan); w[m] = lv[i[m], j[m]] - OY
    head = [G[k] for G in (FIELD, WATER_GRID, TINT_GRID) for k in ("x0", "z0", "step", "nx", "nz")] + [len(BOX)] + [v for b in BOX for v in b]
    return b"".join(np.asarray(a, "<f4").tobytes() for a in (head, g, t, w, lawn_tint()))

# ---------------------------------------------------------------- the water
RIVER_LINE = ((-14, -40), (-7.9, -27.7), (3.6, -11.9), (12.5, 2), (17, 14), (18.5, 24), (18, 36), (17, 52))
WEST = ((-19, -35), (-10, -20), (-5, -8), (1, 2), (3, 10), (2.4, 20), (.8, 28), (.6, 38), (-.6, 41.6), (-3.4, 44.6), (-6.0, 47.6)); EAST = ((9, -35), (16, -20), (21, -8), (28, 0), (33, 10), (36, 20), (37.6, 30), (38.4, 40), (39, 46))
def plane(x0, z0, y0, toward, dip):
    a, d = math.radians(toward), math.tan(math.radians(dip)); return lambda x, z: y0 - ((x - x0) * math.sin(a) + (z - z0) * math.cos(a)) * d

class Water:
    """Flat reaches as one mesh. COLOR: r foam, g distance to the shore (1 = 2 m), b depth (1 = 3 m), a = 0; UV: metres across and along the current; UV2: (speed m/s, 1 where it turns into the game's plain river)"""
    def __init__(self, F, tops, G2): self.F, self.p, self.c, self.uv, self.uv2, self.t = F, [], [], [], [], []; self.top = tops; self.fields = []
    def reach(self, name, poly, level, line, speed, foam=lambda x, z, d: 0 * x, deepest=9.0, fine=.5, clear=1.0, plain=lambda x, z: 0 * x):
        from shapely.geometry import Polygon; from shapely import points, contains
        from scipy.ndimage import distance_transform_edt as edt, map_coordinates
        h = .25; pg = Polygon(poly); x0, z0, x1, z1 = (math.floor(v) - 4 if i < 2 else math.ceil(v) + 4 for i, v in enumerate(pg.bounds)); x0, z0 = x0 // 2 * 2, z0 // 2 * 2
        X, Z = np.meshgrid(np.arange(x0, x1 + h, h), np.arange(z0, z1 + h, h)); L = np.broadcast_to(level(X, Z), X.shape); top = self.top(X, Z); dep = L - top
        dom = contains(pg, points(np.c_[X.ravel(), Z.ravel()])).reshape(X.shape); wet = dom & (dep > 0) & (dep < (deepest(X, Z) if callable(deepest) else deepest))
        from scipy.ndimage import label; lab, nl = label(wet); size = np.bincount(lab.ravel()); wet &= size[lab] * h * h > 2.5
        sc = np.where(wet, edt(wet), -edt(~wet)) * h - .12; rock = dep <= 0; sd = np.where(rock, -edt(rock), edt(~rock)) * h - .12; gz, gx = np.gradient(sc, h); self.fields.append((name, pg, level))      # sc: where the mesh ends, sd: how far the shore is
        S = lambda A, x, z: map_coordinates(A, [(np.asarray(z) - z0) / h, (np.asarray(x) - x0) / h], order=1, mode="nearest")
        cells, stack = [], [(x, z, 2.0) for x in np.arange(x0, x1 - 1.9, 2.0) for z in np.arange(z0, z1 - 1.9, 2.0)]
        while stack:
            x, z, w = stack.pop(); q = np.linspace(0, w, 5); a, b = np.meshgrid(x + q, z + q); d = S(sd, a, b); e = S(sc, a, b)
            if e.max() < -.05: continue
            f = foam(a, b, np.maximum(d, 0)); f = np.broadcast_to(f, d.shape)
            if w > fine and (d.min() < .9 or e.min() < .2 or np.ptp(f) > .25 * w): stack += [(x + i, z + j, w / 2) for i in (0, w / 2) for j in (0, w / 2)]
            else: cells.append((x, z, w))
        ids = {}
        def vid(x, z):
            k = (round(x * 8), round(z * 8))
            if k not in ids: ids[k] = len(self.p) + len(ids)
            return ids[k]
        for x, z, w in cells: [vid(x + i, z + j) for i in (0, w) for j in (0, w)]
        tri = []; have = set(ids)
        for x, z, w in cells:
            ring = []; n = int(round(w / .5))
            for (ax, az), (dx, dz) in zip(((0, 0), (w, 0), (w, w), (0, w)), ((1, 0), (0, 1), (-1, 0), (0, -1))):
                for i in range(n):
                    px, pz = x + ax + dx * .5 * i, z + az + dz * .5 * i
                    if i == 0 or (round(px * 8), round(pz * 8)) in have: ring.append(vid(px, pz))
            if len(ring) == 4: tri += [(ring[0], ring[2], ring[1]), (ring[0], ring[3], ring[2])]
            else: c = vid(x + w / 2, z + w / 2); tri += [(c, ring[(i + 1) % len(ring)], ring[i]) for i in range(len(ring))]
        K = np.array(sorted(ids, key=ids.get), float) / 8; px, pz = K[:, 0].copy(), K[:, 1].copy()
        for _ in range(3):                                                                          # pull the outline onto the true edge: a little under the stone at a shore, flush at a brink
            e, w_ = S(sc, px, pz), S(dep, px, pz); m = e - np.where(w_ > .03, -.02, -.26); m = np.minimum(m, 0); px -= S(gx, px, pz) * m; pz -= S(gz, px, pz) * m
        d = S(sd, px, pz); s, u, _ = chain(line, px, pz); base = len(self.p); w_ = S(dep, px, pz); from collections import Counter
        edge = Counter(); [edge.update(((a, b), (b, c), (c, a))) for a, b, c in tri]                        # thickness where the water leaves an edge
        rims = [(a, b) for (a, b), n_ in edge.items() if (b, a) not in edge and min(w_[a - base], w_[b - base]) > .12 and (name in ("river", "tables") or name == "terrace" and max(pz[a - base], pz[b - base]) < 60)]
        self.p += list(np.c_[px, level(px, pz) - .45 * np.clip(-S(sc, px, pz) - .03, 0, .26), pz]); self.t += tri; self.uv += list(np.c_[u, s]); self.uv2 += list(np.c_[np.full(len(px), speed), np.clip(plain(px, pz), 0, 1)])
        self.c += list(np.c_[np.clip(np.broadcast_to(foam(px, pz, np.maximum(d, 0)), px.shape), 0, 1), np.clip(d / 2, 0, 1), np.clip(S(dep, px, pz) * (clear(px, pz) if callable(clear) else clear) / 3, 0, 1), np.zeros(len(px))])
        for a, b in rims:
            k = len(self.p); q = [self.p[a], self.p[b], self.p[b] - np.array((0, min(.5, w_[b - base] - .02), 0)), self.p[a] - np.array((0, min(.5, w_[a - base] - .02), 0))]; self.p += q; self.t += [(k, k + 2, k + 1), (k, k + 3, k + 2)]
            self.uv += [self.uv[a], self.uv[b], self.uv[b] + np.array((0, .5)), self.uv[a] + np.array((0, .5))]; self.uv2 += [(speed, 0.0)] * 4; self.c += [np.r_[max(.7, self.c[i][0]), 1, .2, 0] for i in (a, b, b, a)]
    def mesh(self):
        P = np.array(self.p); return dict(pos=P, nrm=np.tile((0., 1., 0.), (len(P), 1)), col=np.array(self.c), uv=np.array(self.uv), uv2=np.array(self.uv2), idx=np.array(self.t))

class Sheets:
    """Water that slides and falls: ribbons laid on the stone. COLOR: r strength, g steepness, b edge fade, a = 1; UV: metres across, and along as travel time, so it stretches as it speeds up"""
    def __init__(self, F, top): self.F, self.top = F, top; self.p, self.n, self.c, self.uv, self.uv2, self.t = [], [], [], [], [], []; self.lips, self.feet = [], []
    def fall(self, p, d, foot, fwd, rows, r=.16):
        """One thread of water from p along d: over the edge, down, and on over whatever stone it lands on, never through it. -> rows + 1 places (forward, height), evenly along the way"""
        at, v, out, dt = np.array((0.0, p[1])), np.array((max(.5, fwd * .9), 0.0)), [(0.0, p[1])], .02
        P = lambda q: np.array((p[0] + d[0] * q[0], q[1], p[2] + d[2] * q[0])); G = lambda q: float(self.F.dist(P(q)[None])[0])
        for _ in range(900):
            v[1] -= 9.8 * dt; v[0] = max(v[0], .45); at = at + v * dt; e = G(at)
            if e < r:
                g = np.array((G(at + (.12, 0)) - G(at - (.12, 0)), G(at + (0, .12)) - G(at - (0, .12)))); g /= max(np.linalg.norm(g), 1e-6)
                if g[0] < 0 and g[1] < .3: g = np.array((.3, .95))                                                      # a wall ahead: over it, not back
                at = at + g * (r - e); k = v @ g; v = v - g * min(k, 0); v *= .97
            out.append(tuple(at))
            if at[1] <= foot: break
        Q = np.array(out); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))]; t = np.linspace(0, L[-1], rows + 1); return np.c_[np.interp(t, L, Q[:, 0]), np.interp(t, L, Q[:, 1])]
    def ribbon(self, rows, strength, drop=None, across=8, lift=.12, start=.35, seed=0, v0=1.4, spill=.9):
        """rows: [(xl, zl, xr, zr)] from top to brink, laid on the stone; drop: (forward metres, y at the foot): then it falls free"""
        R = [np.array(r, float) for r in rows]; fine = []
        for a, b in zip(R, R[1:]):
            m = max(1, int(round(np.hypot(*((a + b) / 2 - a)[:2]) * 2 / .7))); fine += [a + (b - a) * i / m for i in range(m)]
        fine.append(R[-1]); U = np.linspace(0, 1, across + 1); G = []
        for r in fine:
            x, z = r[0] + (r[2] - r[0]) * U, r[1] + (r[3] - r[1]) * U; G.append(np.c_[x, self.top(x, z) + lift, z])
        G = np.array(G)
        for j in range(1, len(G)): G[j, :, 1] = np.minimum(G[j, :, 1], G[j - 1, :, 1] + .02)               # never uphill
        for j in range(len(G)): G[j, 1:-1, 1] = np.maximum(np.maximum(G[j, 1:-1, 1], (G[j, :-2, 1] + G[j, 2:, 1]) / 2 - .05), self.top(G[j, 1:-1, 0], G[j, 1:-1, 2]) + .06)      # over a bump, not under it
        side = G[:, -1] - G[:, 0]; side[:, 1] = 0; side /= np.linalg.norm(side, axis=1)[:, None]; G[:, 0] -= side * .12; G[:, -1] += side * .12; G[:, [0, -1], 1] -= .34
        if drop:
            fwd, foot = drop; H = G[-1][1:-1, 1].mean() - foot; m = max(6, int(H / .55)); d = G[-1] - G[-2]; d[:, 1] = 0; d /= np.maximum(np.linalg.norm(d, axis=1), 1e-6)[:, None]; b = G[-1].copy(); b[[0, -1], 1] += .34
            way = np.stack([self.fall(b[i], d[i], foot, fwd, m) for i in range(across + 1)], 1)                     # [row, column, (metres forward, height)]
            for _ in range(2): way[:, 1:-1, 0] = np.maximum(way[:, 1:-1, 0], (way[:, :-2, 0] + 2 * way[:, 1:-1, 0] + way[:, 2:, 0]) / 4)
            q = np.linspace(0, 1, m + 1)[:, None]; mid = b[:, [0, 2]].mean(0); w = np.empty((m + 1, across + 1, 3)); w[..., 1] = way[..., 1]
            w[..., [0, 2]] = mid + (b[:, [0, 2]] - mid) * (1 + .10 * q[..., None]) + d[:, [0, 2]] * way[..., :1]
            for e in (0, -1): w[:, e, [0, 2]] -= d[e, [0, 2]] * (.45 * np.minimum(1, q * 3))                             # the rims tuck into the rock
            G = np.concatenate([G, w[1:]]); self.feet.append((G[-1].mean(0), np.linalg.norm(G[-1][0] - G[-1][-1]), H))
        for _ in range(5):                                                                          # stone that bulges between two rows pushes them out (a boulder standing in the stream does not)
            for a, b in ((G[:-1, 1:-1], G[1:, 1:-1]), (G[:, 1:-2], G[:, 2:-1]), (G[:-1, 1:-2], G[1:, 2:-1])):
                q = ((a + b) / 2).reshape(-1, 3); k = np.clip(.11 - self.F.dist(q), 0, None); k = np.where(k < .42, k, 0)[:, None] * self.F.normals(q); a += k.reshape(a.shape) * .7; b += k.reshape(b.shape) * .7
        self.lips.append(G[0].mean(0))
        n = len(G); du = np.gradient(G, axis=1); dv = np.gradient(G, axis=0); N = np.cross(du, dv); N /= np.maximum(np.linalg.norm(N, axis=2), 1e-9)[..., None]; N *= np.where(N[..., 1:2].mean() < 0, -1, 1)
        L = np.linalg.norm(dv, axis=2); st = np.clip(-dv[..., 1] / np.maximum(L, 1e-6), 0, 1); w = np.linalg.norm(G[:, -1] - G[:, 0], axis=1)
        y0 = G[0, :, 1].mean(); v = np.sqrt(v0 ** 2 + 1.1 * np.maximum(y0 - G[..., 1].mean(1), 0) * 2 * 4.0); tm = np.r_[0, np.cumsum(np.linalg.norm(np.diff(G.mean(1), axis=0), axis=1) / ((v[1:] + v[:-1]) / 2))]
        k = len(self.p); fade = np.minimum(np.minimum(U, 1 - U) * w.mean() / .5, 1); head = np.clip(np.arange(n) * .7 / start, 0, 1)
        for j in range(n):
            s = strength(U, j / (n - 1)) if callable(strength) else np.full(across + 1, strength)
            for i in range(across + 1):
                self.p.append(G[j, i]); self.n.append(N[j, i]); self.c.append((s[i], st[j, i], fade[i] * head[j], 1.0)); self.uv.append(((U[i] - .5) * w[j] + seed * 17.3, tm[j] * 2.4)); self.uv2.append((2.4, G[0, :, 1].mean() - G[j, i, 1]))
        for j in range(n - 1):
            for i in range(across):
                a = k + j * (across + 1) + i; self.t += [(a, a + across + 1, a + 1), (a + 1, a + across + 1, a + across + 2)]
    def mesh(self): return dict(pos=np.array(self.p), nrm=np.array(self.n), col=np.array(self.c), uv=np.array(self.uv), uv2=np.array(self.uv2), idx=np.array(self.t))

def build():
    from scipy.ndimage import map_coordinates
    t = time.time(); say = lambda *a: print("%5.1fs" % (time.time() - t), *a)
    st_ = []; F = stones(st_); tops = F.tops(); say(len(F.solids), "stones", F.D.shape)
    xs, zs = F.o[0] + np.arange(tops.shape[0]) * F.h, F.o[2] + np.arange(tops.shape[1]) * F.h; X, Z = np.meshgrid(xs, zs, indexing="ij")
    TV, TN, TC, TT, grid = terrain(F, st_[0]); say("ground", len(TT), "triangles"); gx, gz, gy_, _ = grid
    def lie(x, z):                                                                                  # the finished ground's height
        q = to_local(np.stack([np.asarray(x, float), np.zeros(np.shape(x)), np.asarray(z, float)], -1)); u, v = q[..., 0] - gx[0, 0], q[..., 2] - gz[0, 0]; m = inside(q[..., 0], q[..., 2]); return np.where(m, map_coordinates(gy_, [v, u], order=1, mode="nearest"), land(x, z))
    GY = lie(X, Z); TOP = np.fmax(tops, GY)
    def top(x, z):                                                                                  # the highest thing there: stone where the sculpture reaches, else the ground
        x, z = np.asarray(x, float), np.asarray(z, float); m = (x > xs[0]) & (x < xs[-1]) & (z > zs[0]) & (z < zs[-1]); return np.where(m, map_coordinates(TOP, [(x - F.o[0]) / F.h, (z - F.o[2]) / F.h], order=1, mode="nearest"), lie(x, z))
    # stone
    V, T = F.surface(); fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    if (np.sum(fn * F.normals(V[T].mean(1)), 1) > 0).mean() < .5: T = T[:, [0, 2, 1]]
    c = V[T].mean(1); T = T[c[:, 1] > lie(c[:, 0], c[:, 2]) - .7]                                  # nothing deep underground
    V, T = simplify(V, T, 27000); src, N, T = shade_normals(V, T); say("stone", len(T), "triangles")
    # water
    foot = lambda x, z, a, b, r: np.clip(1.25 - np.hypot(x - a, z - b) / r, 0, 1)
    nz = lambda x, z, f, o: np.vectorize(lambda a, b: vnoise(a * f + o, 0.0, b * f * .6))(x, z)
    W = Water(F, top, None)
    W.reach("river", tuple((x - (1.6 if z > 15 else 0), z) for x, z in WEST) + tuple((x + (1.6 if z > 15 else 0), z) for x, z in EAST[::-1]), lambda x, z: river_y(z), RIVER_LINE, 1.15, lambda x, z, d: step(8, 22, z) * step(.55, .85, nz(x, z, .42, 5)) * .55 + step(43.4, 46.8, z) * .34, deepest=lambda x, z: np.where(z < 43, 9, 1.2), clear=2.6, fine=1.0, plain=lambda x, z: step(-14, -26.5, .59 * x + .81 * z))      # the game's river ends square to the current: blend into it along the current
    W.reach("terrace", [(-14.5, 48.6), (-6.4, 48.2), (.8, 48.4), (1.6, 55.4), (4.9, 55.6), (4.9, 62.2), (1.0, 62.2), (.7, 60.2), (-9.8, 60.2), (-9.8, 61.0), (-13.0, 61.0), (-14.6, 55)], lambda x, z: plane(-2, 55, -4.72, 0, 3.2)(x, z) + .14, ((-4, 49), (-1, 55), (2.7, 62.4)), .9,
            lambda x, z, d: .06 + .8 * foot(x, z, -2.3, 50.6, 1.9) + .3 * step(60.5, 62.2, z), deepest=.5, clear=3)
    W.reach("tables", [(-13, 61.6), (7.4, 61.6), (10.2, 66), (10.3, 77), (8, 84.3), (-7.8, 84.3), (-13.6, 76)], lambda x, z: plane(0, 71, -10.72, 5, 2.6)(x, z) + .17, ((2, 62), (0, 70), (-4, 76), (-3, 86)), .7,
            lambda x, z, d: .04 + foot(x, z, 2.9, 63.7, 1.9) + foot(x, z, -10.9, 62.4, 1.7), deepest=.8, clear=2.2)
    riffle = lambda x, z: (.16 + .46 * nz(x, z, .5, 2)) * step(77.0, 80.6, z)
    W.reach("pool", [(9.0, 60.8), (13.2, 60.4), (24, 63), (34, 62), (39, 65), (39, 80.4), (10.2, 81), (9.6, 72)], lambda x, z: 0 * x + POOL, ((11.6, 61), (13, 70), (20, 76), (22, 84)), .45,
            lambda x, z, d: np.clip(1.15 * foot(x, z, 11.5, 63.2, 3.0) + .95 * foot(x, z, 12.2, 67, 2.4) + .55 * foot(x, z, 13.6, 71.5, 2.6) + .9 * foot(x, z, 27.6, 69.6, 3.2) + .7 * foot(x, z, 24.4, 66.6, 2.0) + .5 * foot(x, z, 34.6, 64.6, 2.4) + riffle(x, z), 0, 1), clear=lambda x, z: 1 + 1.5 * step(76.5, 79.8, z), fine=1.0)
    W.reach("outflow", [(9.0, 80.0), (36, 79.7), (36, 83), (30, 86.6), (20, 87.2), (8.6, 86.2)], lambda x, z: np.minimum(plane(22, 79.5, -11.12, 0, 3)(x, z), plane(22, 81.5, -11.3, 0, 20)(x, z)) + .17, ((22, 78), (20, 83), (16, 88)), 1.6,
            lambda x, z, d: riffle(x, z), deepest=.9, clear=2.5)
    W.reach("lower", [(-6.4, 84.2), (10, 85.0), (20, 86.6), (31, 86), (34, 90), (19.4, 96), (18.6, 110), (17.0, 131), (13.5, 143.4), (-6.0, 143.4), (-7.4, 131), (-7.6, 110), (-8, 95)], lambda x, z: low_y(z), LOW_LINE, .55,
            lambda x, z, d: .75 * step(89.5, 86.8, z) * step(8, 12, x) + .5 * foot(x, z, -5, 86, 2.6) + .4 * foot(x, z, 9, 86.4, 2.2), deepest=6, fine=1.0, plain=lambda x, z: step(127, 140, z))
    say("water", len(W.t), "triangles")
    K = Sheets(F, top)
    K.ribbon([(3.3, 45.0, 6.0, 44.4), (4.2, 47.2, 7.2, 46.6), (5.3, 50, 9.3, 49.0), (6.2, 53, 11.8, 51.8), (6.8, 56.4, 13.4, 55.4), (7.1, 59.0, 14.0, 58.5), (7.2, 60.4, 14.0, 59.8)], lambda u, t: .80 + .2 * np.sin(u * 9) , (1.9, POOL - .1), across=12, seed=1)
    g = lambda u, c, w: np.exp(-((u - c) / w) ** 2)
    K.ribbon([(22.0, 45.8, 37.6, 44.6), (21.8, 48.8, 38.6, 47.8), (22.0, 52, 38.8, 51.6), (22.7, 56, 38.4, 56), (23.6, 60, 37.8, 60), (24.3, 63.4, 36.4, 63.4), (25.2, 66.4, 34.2, 66.2), (26.0, 68.8, 32.4, 68.6), (26.5, 70.2, 31.4, 70)],
             lambda u, t: .03 + .92 * g(u, .80 - .50 * t, .10 + .10 * t) + .80 * g(u, .13 + .05 * t, .075) + .62 * g(u, .93 - .06 * t, .05 + .035 * t) * step(.12, .3, t) + .30 * g(u, .62 - .1 * t, .05) * step(.3, .5, t), across=22, seed=2)
    K.ribbon([(1.0, 57.6, 4.8, 57.4), (1.0, 59.8, 4.8, 59.6), (1.0, 62.0, 4.8, 62.2)], lambda u, t: .20 + .66 * g(u, .72, .15 + .05 * t) + .56 * g(u, .24, .10 + .05 * t), (1.1, -10.2), across=14, seed=3)      # two spouts side by side
    K.ribbon([(-11.6, 57.2, -9.9, 57.4), (-11.5, 59.0, -9.8, 59.2), (-11.3, 60.0, -9.5, 60.4)], lambda u, t: .52 + .40 * g(u, .5, .26), (1.0, -10.12), across=8, seed=4)
    K.ribbon([(-3.8, 44.4, -1.0, 44.4), (-3.7, 46.0, -1.0, 46.0), (-3.7, 48.4, -.9, 48.4), (-3.7, 50.2, -.9, 50.1)], .78, across=5, seed=5)
    for i, (x, w) in enumerate(((-5.6, 2.2), (9.0, 2.0))): K.ribbon([(x - w / 2, 82.6, x + w / 2, 82.6), (x - w / 2, 84.7, x + w / 2, 84.8)], .7, (.8, low_y(86) - .1), across=5, seed=6 + i)
    say("falls", len(K.t), "triangles")
    # colours: wet where water runs or splashes
    from scipy.spatial import cKDTree
    wt = cKDTree(np.array(K.p)[:, :]); st = np.array(K.c)[:, 0]
    lv = np.full(TOP.shape, np.nan)
    from shapely.geometry import Polygon; from shapely import points, contains
    pts = points(np.c_[X.ravel(), Z.ravel()])
    for name, pg, f in W.fields: m = contains(pg, pts).reshape(X.shape); L = f(X, Z); lv = np.where(m & (L > TOP - .6) & (L - TOP < (1.35 if name == "river" else 9)), np.fmax(lv, L), lv)
    from scipy.ndimage import distance_transform_edt as edt
    near, idx = edt(np.isnan(lv), return_indices=True); lvn = lv[idx[0], idx[1]]
    def wetness(P):
        i, j = np.clip(np.rint((P[:, 0] - F.o[0]) / F.h).astype(int), 0, lv.shape[0] - 1), np.clip(np.rint((P[:, 2] - F.o[2]) / F.h).astype(int), 0, lv.shape[1] - 1)
        a = (1 - step(.04, .42, P[:, 1] - lvn[i, j])) * (1 - step(.3, 1.6, near[i, j] * F.h)); d, q = wt.query(P); return np.maximum(a, (1 - step(.35, 1.5, d)) * np.minimum(st[q] * 1.4, 1))
    C = paint(F, V, N, src, wetness); say("painted")
    CV, CT = V, src[T]; L, solid, floors = built(top); CV, CT = bodies((CV, CT), solid, floors); LP, LN, LC, LT = L.mesh(); say("built", len(LT), "triangles")
    return F, dict(pos=V[src], nrm=N, col=C, idx=T), dict(pos=LP, nrm=LN, col=LC, idx=LT), W, K, (TV, TN, TC, TT, grid), (CV, CT), field(lie, top, lv, F, floors)

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]; out = Path(args[0] if args else ROOT / "build/round-2026-12-21/models/falls"); out.mkdir(parents=True, exist_ok=True)
    F, rock, laid, W, K, (TV, TN, TC, TT, grid), (CV, CT), heights = build()
    loc = lambda m: m | dict(pos=to_local(m["pos"]), nrm=dir_local(m["nrm"]))
    parts = dict(falls_park_terrain=dict(pos=TV, nrm=TN, col=TC, idx=TT), granite_ledges=loc(rock), falls_built=loc(laid), water=loc(W.mesh()), cascade_sheets=loc(K.mesh()))
    marks = [("mist_%d" % i, to_local(np.array(p) + (0, .3, 0))) for i, (p, w, h) in enumerate(K.feet) if h > 2]
    write_glb(out / "falls_core.glb", list(parts.items()) + [("solids-colonly", dict(pos=to_local(CV), idx=CT))] + marks); (out / "falls_field.bin").write_bytes(heights)
    for k, v in parts.items(): write_glb(out / (k + ".glb"), [(k, v)])
    print({k: len(v["idx"]) for k, v in parts.items()} | dict(solids=len(CT), field=len(heights)), (out / "falls_core.glb").stat().st_size)
    if "--install" in sys.argv:
        for a, b in (("falls_core.glb", "game/assets/v3/falls_core.glb"), ("falls_field.bin", "game/data/falls_field.bin")): new = ROOT / (b + ".new"); new.write_bytes((out / a).read_bytes()); os.replace(new, ROOT / b)      # a new file: the old one shares its data with other folders
