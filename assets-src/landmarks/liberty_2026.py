#!/usr/bin/env python3
"""The Liberty Bridge over the falls of the Reedy, Greenville: the near and the far model.

    python3 assets-src/landmarks/liberty_2026.py OUT_FOLDER      writes liberty_bridge.glb and liberty_bridge_lod1.glb

Deck and masts follow game/world/liberty.gd: its constants are read from that file, so they cannot drift apart
(tools/check_liberty.gd compares the result). Frame: Falls Park's own, +x west, +y up, +z upriver to the falls, metres.
A place on the bridge is (a, s, y): angle along the deck, metres out from its centre line (+ is the mast side), metres over
the walking surface. The cable's path, the three sockets on each mast and the frames under the deck are measured from photos.

No pictures: vertex colours, and a finish code (UV2.x * 16) that tells game/world/liberty.gdshader what to draw. UV2.y is how
much of the handrail's light arrives there at night. Cables are strips without width; game/world/liberty_wire.gdshader gives it.
"""
import json, re, struct, sys
from math import atan2, cos, degrees, hypot, pi, sin, tau
from pathlib import Path
import numpy as np

GD = (Path(__file__).resolve().parents[2] / "game/world/liberty.gd").read_text()


def number(name):
    text = re.search(rf"^const {name} := (.*)$", GD, re.M)[1].split("#")[0].replace("Vector2", "")
    got = [float(q) for q in re.findall(r"-?\d+\.?\d*", text)]
    return got if len(got) > 1 else got[0]


CENTER, R, EAST, WEST = number("CENTER"), number("RADIUS"), number("EAST"), number("WEST")
WALK, RAIL_S, RAIL_Y, THICK = number("WALK"), number("RAIL_S"), number("RAIL_Y"), number("THICK")
MAST_A, TIP_S, TIP_Y, LEAN, PAD_Y = number("MAST_A"), number("MAST_TIP_S"), number("MAST_TIP_Y"), number("LEAN"), number("PAD_Y")
STEP = (WEST - EAST) / 68                         # from railing post to railing post
EDGE = 1.95                                       # centre line to the outer face of the edge beam
RAIL = .037                                       # radius of the handrail
UP = np.array((0., 1., 0.))


def deck_y(a):
    d = -degrees(a) - 8.0
    return (-8.66484393e-05 * d - 4.33944634e-02) * d + 5.64952
def out(a): return np.array((sin(a), 0., -cos(a)))
def west(a): return np.array((cos(a), 0., sin(a)))
def lift(a, s, y): return np.array((CENTER[0] + (R + s) * sin(a), y, CENTER[1] - (R + s) * cos(a)))     # y in the frame
def at(a, s=0., y=0.): return lift(a, s, deck_y(a) + y)                                                  # y over the deck
def unit(v): return np.asarray(v, float) / np.linalg.norm(v)
def bay(k): return EAST + (2 * k + 1) * STEP      # cross frame k = 0..33 stands midway between two posts
def axis(i, y): return lift(MAST_A[i], TIP_S - (TIP_Y - y) * LEAN, y)


# ---------------------------------------------------------------------------------------------------- paint
PAINT, DECK, STEEL, LIGHT, MAST, CONCRETE, STONE = range(7)      # finish codes of liberty.gdshader
WHITE, FRAME, SOFFIT, IVORY = (PAINT, "f4f0e6"), (PAINT, "e9e3d8"), (PAINT, "c3bab0"), (MAST, "f4f0e6")
RAILING, SLEEVE, CLAMP, SOCKET, PIN = (STEEL, "c8cecf"), (STEEL, "737c81"), (STEEL, "879095"), (STEEL, "4d5256"), (STEEL, "949a9c")
CREAM, FLOOR, LAMP, GAP, CABLEBAND = (CONCRETE, "ddd2be"), (DECK, "a3a7ab"), (LIGHT, "f6f3ea"), (PAINT, "4a4244"), (STEEL, "757c81")
CABLE, ROD, THREAD = "79838a", "727c82", "f6f2e8"
FIELD = "a8967f b5a388 9a8974 a58f76 b09c84 8f8273 ab9d8c 9f8670".split()     # the park's fieldstone


def rgb(h): return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


class Mesh:
    """Points and normals in rows. Neighbours share corners, so a surface is as smooth as the normals it is given."""
    def __init__(self): self.v, self.i, self.n = [], [], 0

    def put(self, P, N, paint, uv, wash, tone):
        P, N = np.asarray(P, float), np.asarray(N, float); shape = P.shape[:-1]
        N = np.broadcast_to(N, P.shape); N = N / np.linalg.norm(N, axis=-1, keepdims=True)
        one = lambda q: np.broadcast_to(np.asarray(q, float), shape)[..., None]
        tint = np.sqrt(one(tone)) * np.array(rgb(paint[1]), float)         # the shader squares the tint
        self.v.append(np.concatenate([P, N, np.broadcast_to(uv, shape + (2,)), one(paint[0] / 16), one(wash), tint], -1).reshape(-1, 13))
        k = self.n + np.arange(np.prod(shape)).reshape(shape); self.n += k.size
        return P, N, k

    def tri(self, a, b, c, n):                                             # each (points, indices); wound to face along n
        w = np.cross(b[0] - a[0], c[0] - a[0]); keep = np.linalg.norm(w, axis=-1) > 1e-9; turn = (w * n).sum(-1) < 0
        self.i.append(np.stack([a[1], np.where(turn, c[1], b[1]), np.where(turn, b[1], c[1])], -1)[keep])

    def grid(self, P, N, paint, uv=(.5, .5), wash=0., tone=1., ring=False):
        P, N, k = self.put(P, N, paint, uv, wash, tone)
        if ring: P, N, k = (np.concatenate([q, q[:, :1]], 1) for q in (P, N, k))
        a, b, c, d = ((P[y, x], k[y, x]) for y, x in ((slice(-1), slice(-1)), (slice(-1), slice(1, None)), (slice(1, None), slice(1, None)), (slice(1, None), slice(-1))))
        n = N[:-1, :-1] + N[:-1, 1:] + N[1:, 1:] + N[1:, :-1]
        self.tri(a, b, c, n); self.tri(a, c, d, n)

    def fan(self, pts, normal, paint, wash=0., tone=1., uv=(.5, .5)):      # a convex plate
        P, N, k = self.put(pts, normal, paint, uv, wash, tone)
        self.tri((P[:1], np.repeat(k[:1], len(P) - 2)), (P[1:-1], k[1:-1]), (P[2:], k[2:]), N.sum(0))

    def slab(self, pts, normal, half, paint, wash=0., tone=1.):            # the same with thickness
        pts, h = np.asarray(pts, float), unit(normal) * half
        for k in (-1, 1): self.fan(pts + h * k, h * k, paint, wash, tone)
        for a, b in zip(pts, np.roll(pts, -1, 0)):
            n = np.cross(b - a, h); n *= np.sign(n @ (a + b - 2 * pts.mean(0)))
            self.grid([[a - h, a + h], [b - h, b + h]], n, paint, (.5, .5), wash, tone * .9)

    def tube(self, path, radius, paint, n=8, ends="", wash=0., tone=1., along=None):       # ends: "a", "b" or "ab" are closed
        P = np.asarray(path, float); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]
        r = np.broadcast_to(np.asarray(radius, float), len(P)); x = np.cross(T[0], UP if abs(T[0][1]) < .9 else (1, 0, 0)); N = []
        for t in T:
            x = unit(x - t * (x @ t)); y = np.cross(t, x); N.append([x * cos(q) + y * sin(q) for q in (np.arange(n) + .5) * tau / n])
        ring = P[:, None] + np.array(N) * r[:, None, None]; uv = np.full((len(P), n, 2), .5)
        if along is not None: uv[..., 1] = np.asarray(along)[:, None]
        self.grid(ring, N, paint, uv, column(wash), column(tone), True)
        for e, j, k in (("a", 0, -1), ("b", -1, 1)):
            if e in ends: self.fan(ring[j], T[j] * k, paint, np.ravel(wash)[j], np.ravel(tone)[j])

    def bar(self, rows, paint, cut=.3, top=False, wash=0., tone=1.):
        """a squared bar with softened edges through rows of (centre, half width, half depth); top: closed with a rounded rim"""
        P, N = [], []
        for c, u, v in rows:
            U, V = unit(u), unit(v); e = cut * min(np.linalg.norm(u), np.linalg.norm(v)); p, q = u - U * e, v - V * e
            P.append([c + u - q, c + u + q, c + p + v, c - p + v, c - u + q, c - u - q, c - p - v, c + p - v]); N.append([U, U, V, V, -U, -U, -V, -V])
        lid = unit(rows[-1][0] - rows[0][0])
        if top: N[-1] = [lid] * 8
        self.grid(P, N, paint, (.5, .5), column(wash), column(tone), True)
        if top: self.fan(P[-1], lid, paint, np.ravel(wash)[-1], np.ravel(tone)[-1])

    def lathe(self, mid, prof, paint, n=20, tone=1.):                      # prof: (radius, y in the frame) from the top down
        r, y = np.array(prof, float).T; seg = np.stack([-np.diff(y), np.diff(r)], 1); seg *= np.linalg.norm(seg, axis=1)[:, None]
        nrm = np.zeros((len(r), 2)); nrm[:-1] += seg; nrm[1:] += seg       # long faces win over short bevels, so edges look worn round
        d = np.array([(cos(q), 0, sin(q)) for q in np.arange(n) * tau / n])
        self.grid(np.array((mid[0], 0, mid[2])) + d * r[:, None, None] + UP * y[:, None, None], d * nrm[:, :1, None] + UP * nrm[:, 1:, None], paint, (.5, .5), 0., column(tone), True)

    def data(self): return np.concatenate(self.v), np.concatenate(self.i)


def column(q): return q if np.ndim(q) == 0 else np.asarray(q, float)[:, None]


class Wires:
    """Centre lines: two points on one spot, the shader pulls them apart. NORMAL is the direction, UV (side, radius * 10), COLOR.a light at night."""
    def __init__(self): self.v, self.i, self.n = [], [], 0

    def line(self, pts, r, color, wash=0.):
        P = np.asarray(pts, float); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; m = len(P)
        for side in (0, 1):
            self.v.append(np.concatenate([P, T, np.tile((side, r * 10, 0, 0), (m, 1)), np.tile(rgb(color), (m, 1)), np.broadcast_to(np.asarray(wash, float), m)[:, None] * 255], 1))
        a = self.n + np.arange(m - 1); b = a + m; self.n += 2 * m
        self.i.append(np.stack([a, b, b + 1, a, b + 1, a + 1], 1).reshape(-1, 3))

    data = Mesh.data


# ---------------------------------------------------------------------------------------------------- deck and railing
STRIP = [0, .02, .125, .145, .25, .27]            # the expansion strip at both ends: gap, plate, gap, plate, gap
# the edge of the deck from the curb down to the soffit: (s, y), direction it faces, light at night
SIDE = [((WALK, 0), (-1, .3), .8), ((WALK + .015, .07), (-.2, 1), .9), ((EDGE - .035, .07), (.2, 1), .8), ((EDGE, .035), (1, .2), .4), ((EDGE, -THICK + .035), (1, -.2), .1),
        ((EDGE - .035, -THICK), (.2, -1), .04), ((EDGE - .10, -THICK), (0, -1), .04)]
SIDE_LOW = [((WALK, 0), (-.5, 1), .8), ((WALK, .07), (0, 1), .9), ((EDGE, .07), (1, .6), .5), ((EDGE, -THICK), (1, -.3), .1)]


def deck(m, low):
    """one continuous section: walking surface, raised curb, edge beam, soffit; a steel expansion strip across both ends"""
    aa = [EAST] + [EAST + j * STEP for j in range(1, 68, 2 if low else 1)] + [WEST]; edge = SIDE_LOW if low else SIDE
    for z in (-1, 1):
        for (p, n, l), (q, o, k) in zip(edge, edge[1:]):
            m.grid([[at(a, z * p[0], p[1]), at(a, z * q[0], q[1])] for a in aa], [[out(a) * z * n[0] + UP * n[1], out(a) * z * o[0] + UP * o[1]] for a in aa], WHITE, (.5, .5), [[l, k]] * len(aa))
    m.grid([[at(a, z * edge[-1][0][0], -THICK) for z in (-1, 1)] for a in aa], -UP, SOFFIT, (.5, .5), .03, .92)
    def across(aa, paint, wash=0.): m.grid([[at(a, -WALK), at(a, WALK)] for a in aa], UP, paint, [[(z * WALK, (a - EAST) * R) for z in (-1, 1)] for a in aa], wash)
    across([EAST + STRIP[-1] / R] + aa[1:-1] + [WEST - STRIP[-1] / R], FLOOR)
    for a, z in ((EAST, 1), (WEST, -1)):
        for k, (p, q) in enumerate(zip(STRIP, STRIP[1:])): across([a + z * p / R, a + z * q / R], CLAMP if k % 2 else GAP, .3)
        for rim in [((-EDGE, 0), (EDGE, 0), (EDGE, -THICK), (-EDGE, -THICK))] + [((s * WALK, 0), (s * WALK, .07), (s * EDGE, .07), (s * EDGE, 0)) for s in (-1, 1)]:
            m.fan([at(a, *q) for q in rim], west(a) * -z, WHITE)


def railing(m, w, low):
    top = RAIL_Y - RAIL                                                    # the middle of the rail
    lean = lambda y: 2.02 + .05 * y                                        # the posts stand a little outwards
    last = (EAST + .42 / R, WEST - .42 / R)                                # a broad plate at each end takes the thin cables
    for z in (-1, 1):
        if low:
            aa = [EAST + .15 / R] + [EAST + j * STEP for j in range(2, 67, 2)] + [WEST - .15 / R]
            for y0, y1, paint, wash in ((RAIL_Y - .10, RAIL_Y, RAILING, .5), (.30, .36, WHITE, .7), (.62, .68, WHITE, .8)):
                m.grid([[at(a, z * lean(y0), y0), at(a, z * lean(y1), y1)] for a in aa], [[out(a) * z + UP * .5] * 2 for a in aa], paint, (.5, .5), wash)
            m.grid([[at(a, z * (RAIL_S - .05), RAIL_Y - .13), at(a, z * (RAIL_S + .02), RAIL_Y - .10)] for a in aa], [[out(a) * -z - UP * .6] * 2 for a in aa], LAMP, (.5, .5), 1.)
            for j in range(1, 67, 2):
                a = EAST + (j + .5) * STEP; m.grid([[at(a, z * lean(y), y) + west(a) * h for h in (-.05, .05)] for y in (-.05, top)], out(a) * z, WHITE, (.5, .5), [[.5] * 2, [.95] * 2])
            continue
        for j in range(66 + 2):                                            # 66 posts and the 2 plates: 68 brackets a side
            a = last[j - 66] if j > 65 else EAST + (j + 1.5) * STEP; wide = .17 if j > 65 else .034
            m.bar([(at(a, z * lean(y), y), out(a) * z * r, west(a) * wide * k) for y, r, k in ((-.335, .046, 1.), (.05, .045, .97), (top - .02, .033, .88))], WHITE, .42, False, [.15, .55, .95], [.86, .97, 1.])
        # the rail runs past the plate, turns down in a half circle and comes back to it
        bend = [(.42, -.30), (.29, -.30)] + [(.27 - .15 * sin(q), -.15 - .15 * cos(q)) for q in np.arange(1, 6) * pi / 6] + [(.29, 0), (.42, 0)]
        run = [(EAST + d / R, y) for d, y in bend] + [(EAST + j * STEP, 0) for j in range(1, 68)] + [(WEST - d / R, y) for d, y in bend[::-1]]
        m.tube([at(a, z * RAIL_S, top + y) for a, y in run], RAIL, RAILING, 8, "", .28, 1., [(a - EAST) * R if y == 0 else .8 for a, y in run])
        aa = [last[0]] + [EAST + j * STEP for j in range(1, 68)] + [last[1]]     # the light line, let into the lower inner side of the rail
        rim = [(cos(q), sin(q)) for q in (-2.70, -1.60)]
        m.grid([[at(a, z * (RAIL_S + RAIL * 1.1 * c), top + RAIL * 1.1 * s) for c, s in rim] for a in aa], [[out(a) * z * c + UP * s for c, s in rim] for a in aa], LAMP, (.5, .5), 1.)
        aa = [last[0]] + [EAST + (j + .5) * STEP for j in range(2, 67, 2)] + [last[1]]
        for y in np.arange(11) * .076 + .10: w.line([at(a, z * lean(y), y) for a in aa], .0055, THREAD, .45 + .5 * y)


# ---------------------------------------------------------------------------------------------------- under the deck
# A cross frame is one plate with a rounded three-cornered hole, measured on two frames of a photo from the pool. Pairs of (s, y):
WEB = [((-1.80, -.30), (-1.82, -.335)), ((-.90, -.30), (-.92, -.57)), ((.02, -.30), (-.28, -.755))]                      # soffit, lower edge
RING = [((.02, -.30), (.20, -.43)), ((-.28, -.755), (.20, -.43)), ((.30, -.925), (.52, -.72)), ((.75, -1.12), (.71, -.92)), ((1.0, -1.21), (.90, -1.055)),
        ((1.25, -1.24), (1.13, -1.10)), ((1.44, -1.17), (1.34, -1.0)), ((1.54, -1.0), (1.455, -.79)), ((1.64, -.69), (1.485, -.61)), ((1.83, -.30), (1.45, -.48)),
        ((1.38, -.30), (1.31, -.42)), ((.02, -.30), (.20, -.43))]                                                        # outline, hole
NODE = 1.25                                       # the struts of a frame and the row of cables below meet it here
ROW = -1.385                                      # the middle of that row: four cables lying side by side


def frames(m, w, low):
    for k in range(2 if low else 1, 33, 2 if low else 1):
        a = bay(k); t = west(a); p = lambda s, y: at(a, s, y)
        if low:
            for c in ([p(-1.8, -.31), p(.1, -.31), p(NODE, -1.3)], [p(1.42, -.31), p(1.83, -.31), p(NODE, -1.3)]): m.fan(c, t, WHITE, .04)
            for d in (-1, 1): b = a + d * 2 * STEP; m.fan([p(NODE, -1.2), at(b, 1.62, -.31), at(b, 1.84, -.31)], t * .1 - UP, WHITE, .04)
            continue
        h = t * .042; web, ring = (np.array([[p(*q) for q in row] for row in rows]) for rows in (WEB, RING))
        for rows, hole in ((web, 0), (ring, 1)):
            away = rows[:, 0] - rows[:, 1] if hole else rows[:, 1] - rows[:, 0]; away /= np.linalg.norm(away, axis=1)[:, None]
            rim = (rows[:, 0] @ UP < at(a, 0, -.31)[1])[:, None] * away if hole else away * 0     # what touches the soffit stays flat, free edges look worn round
            tone = .84 + .16 * np.clip((deck_y(a) - .3 - rows[..., 1]) / .5, 0, 1)
            for z in (-1, 1): m.grid(rows + h * z, np.stack([t * z + rim * .7, t * z + away * (-.7 if hole else .7)], 1), FRAME, (.5, .5), .05, tone)
            for q, n in ((ring[1:10, 0], away[1:10]), (ring[1:, 1], -away[1:])) if hole else ((web[:, 1], away),):
                m.grid(np.stack([q - h, q + h], 1), np.stack([n - t * .4, n + t * .4], 1), FRAME, (.5, .5), .05, .92)
        m.slab([p(*q) for q in ((1.955, -.34), (2.03, -.34), (2.15, .02), (2.15, .14), (2.09, .19), (2.02, .14), (1.955, .02))], t, .036, WHITE, .3)     # the ear that holds the hanger
        for d in (-1, 1): m.tube([p(NODE, -1.17), at(a + d * STEP, 1.72, -.31)], .078, FRAME, 4, "", .05, .95)
        m.bar([(p(NODE, y), t * u, out(a) * v) for y, u, v in ((ROW - .02, .15, .25), (ROW + .09, .17, .26), (-1.19, .13, .18))], CABLEBAND, .3, True, .04)     # saddle
    aa = [EAST + 2.9 / R] + [bay(k) for k in range(2 if low else 1, 33, 2 if low else 1)] + [WEST - 2.9 / R]
    if low: row = [((-.2, .05), (-1, 1)), ((-.2, -.05), (-1, -1)), ((.2, -.05), (1, -1)), ((.2, .05), (1, 1))]
    else: row = [((-.2, .045), (-1, 1))] + [q for c in (-.15, -.05, .05, .15) for q in (((c - .042, -.012), (-1, -.5)), ((c, -.05), (0, -1)), ((c + .042, -.012), (1, -.5)))] + [((.2, .045), (1, 1))]
    m.grid([[at(a, NODE + s, ROW + y) for (s, y), n in row] for a in aa], [[out(a) * n[0] + UP * n[1] for q, n in row] for a in aa], CABLEBAND, (.5, .5), .03, 1., True)


# ---------------------------------------------------------------------------------------------------- masts and cables
PROFILE = [(0, .177), (1.82, .219), (2.39, .264), (3.08, .294), (6.04, .359), (9.0, .408), (14.25, .456), (19.4, .462), (24.3, .416), (28.0, .331), (30.3, .262)]   # metres below the tip, radius
HEAD = 1.89                                       # the cables meet the mast this far below its tip
SPAN = [(2.24, .36), (2.61, 1.17), (3.40, 2.34), (4.45, 3.93), (5.85, 5.93), (7.75, 8.43), (10.25, 11.52), (13.42, 15.25)]     # side span, frames 1..8: metres out, metres over the deck
STAY, STAY_Y = .323, (-3.02, -2.55)               # the backstay: metres out per metre down, height of its block
SUNK = (4.3, 3.0)                                 # how deep the pads go below their top: 1.5 m into the lowest ground beside them


def cable(k):
    """the one main cable at frame k = 1..32; picked clamp by clamp from the photo taken on the deck. The masts stand at 8.55 and 24.45"""
    q = abs(k - 16.5) / 7.95; east = k < 16.5
    s, h = SPAN[(k if east else 33 - k) - 1] if q > 1 else (3 + 9.3 * q ** 2 + 3 * q ** 4, 3.3 + 11.9 * q ** 2 + 1.65 * q ** 4)
    return at(bay(k), s, h * (1 if east else 1 - .11 * min(q, 1) ** 3))    # the heads are level, the deck climbs to the west


def anchor(i): return at((EAST + .80 / R, WEST - .80 / R)[i], 2.44, .07)   # where the main cable ends
def head(i): tip = axis(i, TIP_Y); up = unit(tip - axis(i, PAD_Y[i])); return tip - up * HEAD, up
def stay(i): return lift(MAST_A[i], TIP_S + (head(i)[0][1] - STAY_Y[i]) * STAY, STAY_Y[i])
def glow(p): return .5 * max(0., 1 - (p[1] - deck_y(atan2(p[0] - CENTER[0], CENTER[1] - p[2]))) / 5) ** 2     # the handrail's light fades upwards


def ear(m, i, to, reach, low):
    """a pointed plate, a round pin and a dark teardrop socket hold each cable; returns where the cable leaves the socket"""
    h, up = head(i); d = unit(to - h); flat = unit(d - up * (d @ up)); n = np.cross(up, flat); v = np.cross(n, d); v *= np.sign(v @ up); pin = h + d * reach
    m.slab([h + up * .11 + flat * .18, pin + v * .17 + d * .07, pin - v * .17 + d * .02, h - up * .80 + flat * .22], n, .06, WHITE)
    drop = [(-.26, .08, .10), (-.215, .165, .14), (-.10, .222, .160), (.06, .234, .165), (.23, .205, .160), (.41, .160, .142), (.57, .123, .123), (.70, .110, .110)]
    c = 4 if low else 12; P, N = [], []
    for x, ru, rn in drop[1::3] + drop[-1:] if low else drop:              # between a circle and a box: flat cheeks, round corners
        q = [(cos((j + .5) * tau / c), sin((j + .5) * tau / c)) for j in range(c)]; e = [min(1 / max(abs(a), abs(b)) ** .55, 1.22) for a, b in q]
        P.append([pin + d * x + v * a * ru * f + n * b * rn * f for (a, b), f in zip(q, e)]); N.append([v * a / ru + n * b / rn for a, b in q])
    m.grid(P, N, SOCKET, ring=True); m.fan(P[0], -d, SOCKET)
    if not low:
        for k in (-1, 1): m.tube([pin + n * k * x for x in (.12, .215, .23)], [.115, .108, .080], PIN, 10, "b")
        m.tube([pin + d * x for x in (.68, .79, .83)], [.119, .119, .080], SOCKET, 10, "ab")
    return pin + d * .80


def masts(m, w, low):
    n = 8 if low else 24; ends = []
    for i in (0, 1):
        foot, (h, up), a = axis(i, PAD_Y[i]), head(i), MAST_A[i]; tip = h + up * HEAD; L = np.linalg.norm(tip - foot)
        o = unit(out(a) - up * (out(a) @ up)); x = np.cross(o, up)         # o: the way the mast leans
        k = (L - 9) / (31.27 - 9)                                          # the west pad lies higher: that mast's lower part is shorter, tip and lean are the same
        prof = [(u if u < 9 else 9 + (u - 9) * k, r) for u, r in (PROFILE[::3] + PROFILE[-1:] if low else PROFILE)] [:-1] + [(L - .46, .245)]
        turn = np.arange(n) * tau / n; d = np.array([x * cos(q) + o * sin(q) for q in turn])
        cut = lambda r: tip + d * r + up * 1.45 * r * np.sin(turn)[:, None]     # the tip: sliced clean at a slant, nothing on it
        rows = [cut(prof[0][1])] + [tip - up * u + d * r for u, r in prof[1:]]
        m.grid(rows, np.broadcast_to(d, (len(rows), n, 3)), IVORY, [[(j / n, 1 - u / L) for j in range(n)] for u, _ in prof], ring=True)
        face = unit(up - o * 1.45); lip = cut(.142)
        m.grid([rows[0], lip], face, IVORY, (.5, .02), ring=True)
        if not low: m.grid([lip, lip - up * .05], [-d] * 2, (MAST, "b9b3a8"), (.5, .02), ring=True)
        m.fan(lip - up * (0 if low else .05), face, (MAST, "c9c5ba"), uv=(.5, .02))
        # three sockets on each head: the main cable to both sides, and one straight stay that leans out behind the mast
        ends.append([ear(m, i, cable(k), .84, low) for k in ((8, 9), (24, 25))[i]]); s = ear(m, i, stay(i), 1.12, low); down = unit(stay(i) - s)
        w.line([s, stay(i) - down * .6], .045, CABLE)
        m.lathe(foot, [(r, PAD_Y[i] - y) for r, y in (((0, 0), (.66, 0), (.68, SUNK[i])) if low else ((0, 0), (.62, 0), (.67, .025), (.67, .10), (.62, .12), (.59, .15), (.61, .7), (.68, SUNK[i])))], CREAM, 8 if low else 20,
                [1, 1, .75] if low else [1, 1, 1, .97, .72, .86, .9, .7])
        for y0, y1, r in ((-.02, .46, .15),) if low else ((.33, .47, .165), (.20, .345, .125), (.10, .215, .165), (-.02, .11, .115)): m.tube([foot + up * y for y in ((y0, y1) if low else (y0, y0 + .02, y1 - .02, y1))], r if low else [r - .02, r, r, r - .02], IVORY, 6 if low else 16, "" if low else "b", 0., .9)
        m.bar([(stay(i) + UP * y + out(a) * .12, west(a) * (.52 - g), out(a) * (.42 - g)) for y, g in ((-2.3, 0), (-.02, 0), (.10, .10))][::2 if low else 1], CREAM, .3, True, 0., [.7, 1.] if low else [.7, .97, 1.])
        if low: continue
        m.tube([stay(i) - down * x for x in (1.0, .9, .35, -.1)], [.05, .085, .10, .10], SOCKET, 8, "a")
        m.fan([foot + up * .46 + q * .245 for q in d], -up, IVORY, 0., .7)
    for run in ([anchor(0)] + [cable(k) for k in range(1, 9)] + [ends[0][0]], [ends[0][1]] + [cable(k) for k in range(9, 25)] + [ends[1][0]], [ends[1][1]] + [cable(k) for k in range(25, 33)] + [anchor(1)]):
        w.line(run, .054, CABLE, [glow(p) for p in run])
    for k in range(2 if low else 1, 33, 2 if low else 1):
        a, p = bay(k), cable(k); eye = at(a, 2.09, .12); far = np.linalg.norm(eye - p); d = unit(eye - p); t = unit(cable(min(k + 1, 32)) - cable(max(k - 1, 1)))
        if low: w.line([p, eye], .02, ROD, [0, .4]); continue
        drop = min(.30, far * .6)
        m.tube([p - t * .15, p + t * .15], .080, CLAMP, 8, "ab", glow(p)); m.slab([p - t * .15, p + t * .15, p + t * .05 + d * drop, p - t * .05 + d * drop], np.cross(t, d), .024, CLAMP, glow(p))
        if far < 1.2: continue
        m.tube([p + d * (drop - .05), p + d * (drop + .42)], [.044, .030], SLEEVE, 6, "a", glow(p)); m.tube([eye - d * x for x in (-.02, .40, .52)], [.046, .040, .026], SLEEVE, 6, "a", [.6, .75, .75])
        ups = [q for q in (.5, 1.6, 3.2, 5.5) if q < far - .8]; w.line([eye - d * q for q in ups] + [p + d * .6], .0155, ROD, [.8 * max(0., 1 - q / 6) ** 1.5 for q in ups] + [glow(p)])


# ---------------------------------------------------------------------------------------------------- the two ends
BOTTOM = (-3.6, 4.6)                              # the abutments go 1.5 m under the lowest ground around them
UNDER = (-.13, -.27)                              # top of the cable's block below the deck: in the west it lies under the terrace's flagstones (it showed through them)
GROUND = ((-2.4, .5, -1.1), (6.9, 5.9, 7.2))      # where their stones start: river corner on the falls side, on the mast side, bank corner on the falls side


def abutments(m, low):
    rnd = np.random.default_rng(1909)
    for i, (a0, z) in enumerate(((EAST, 1), (WEST, -1))):
        t, o = west(a0) * z, out(a0); p = lambda d, s, y: at(a0 + z * d / R, s, y); floor = lambda d, s: p(d, s, 0) * (1, 0, 1) + UP * BOTTOM[i]
        def block(d0, d1, s0, s1, top, paint=CREAM, foot=None, rim=.05, wash=.05):     # a block between two distances from the end and two offsets
            y = p((d0 + d1) / 2, 0, top)[1]; mid = p((d0 + d1) / 2, (s0 + s1) / 2, 0) * (1, 0, 1)
            m.bar([(mid + UP * h, t * ((d1 - d0) / 2 - g), o * ((s1 - s0) / 2 - g)) for h, g in ((BOTTOM[i] if foot is None else y - foot, 0), (y - rim, 0), (y, rim))], paint, .25, True, wash, [.8 if foot is None else .95, 1., 1.])
        block(.06, 2.35, 2.16, 3.75, UNDER[i], rim=.07)                    # beside the deck: the block that holds the main cable
        ring = lambda g, y: [p(d + g * (d > 0), s + g * np.sign(s), y) for d, s in ((0, -2.62), (3.07, -2.62), (3.07, 2.62), (0, 2.62))]
        if low:
            m.grid([[q * (1, 0, 1) + UP * BOTTOM[i] for q in ring(-.07, 0)], ring(-.07, -.3)], [-o - t * .3, t - o, t + o, o - t * .3], (STONE, FIELD[0]), tone=[[.8] * 4, [1.] * 4]); m.fan(ring(0, -.31), UP, CREAM); continue
        # a cream cap right under the beams, cream piers at the corners, fieldstone between them
        cap = [ring(-.07, -.66), ring(0, -.62), ring(0, -.36), ring(-.05, -.315)]
        for c, n in ((0, -o), (1, t), (2, o)): m.grid([r[c:c + 2] for r in cap], [[n + UP * v] * 2 for v in (-1, -.2, .2, 1)], CREAM, (.5, .5), .05)
        m.fan(cap[-1], UP, CREAM, .1); m.fan(cap[0], -UP, CREAM, 0., .7)
        core = [(0, -2.46), (2.90, -2.46), (2.90, 2.46), (0, 2.46)]
        for c, n in ((0, -o), (1, t), (2, o), (3, -t)): e = (core[c], core[(c + 1) % 4]); m.grid([[floor(*q) for q in e], [p(*q, -.6) for q in e]], n, CREAM if c == 3 else (STONE, "776a61"), tone=.8)
        for d0, d1, s0 in ((2.52, 3.0, -2.55), (2.52, 3.0, 2.08), (0, .42, -2.55)): block(d0, d1, s0, s0 + .47, -.62, rim=.02)
        g = GROUND[i]
        stones(m, rnd, p(.42, -2.46, -.64), p(2.52, -2.46, -.64), -o, g[2], g[0]); stones(m, rnd, p(2.90, -2.08, -.64), p(2.90, 2.08, -.64), t, g[0], g[1])
        block(.10, .72, 2.18, 2.86, .30, foot=.5, wash=.3)                 # the raised nose that swallows the cable's threaded socket
        q = anchor(i); d = unit(cable((1, 32)[i]) - q)
        m.tube([q + d * x for x in (-.2, .62, .66, 1.02, 1.06)], [.115, .115, .092, .088, .066], SOCKET, 10, "b", .25); m.tube([q + d * .02, q + d * .10], .16, PIN, 6, "ab", .25)


def stones(m, rnd, a, b, n, low_a, low_b):
    """laid fieldstone between two upper corners: wavy courses of cushions, each with its own colour, a little proud of the wall"""
    wide = hypot(*(b - a)[[0, 2]]); along = unit((b - a) * (1, 0, 1)); spot = lambda q: a * (1, 0, 1) + along * q[0] + UP * q[1]
    foot, top = (lambda x: low_a + (low_b - low_a) * x / wide), (lambda x: a[1] + (b[1] - a[1]) * x / wide); y, wave = min(low_a, low_b), lambda x: 0 * x
    while y < max(a[1], b[1]):
        high, f, g = rnd.uniform(.24, .44), rnd.uniform(1.2, 2.8), rnd.uniform(0, tau); over = lambda x, h=y + high, f=f, g=g: h + .05 * np.sin(f * x + g)
        under = (lambda x, h=y, wave=wave: h + wave(x)); x = -rnd.uniform(0, .3)
        while x < wide:
            x0, x1 = max(x, 0), min(x + rnd.uniform(.34, 1.05), wide); x = x1 if x1 < wide else wide + 1
            if wide - x1 < .2: x1, x = wide, wide + 1
            c = np.array([(q, min(e(q), top(q))) for q, e in ((x0, under), (x1, under), (x1, over), (x0, over))])
            if x1 - x0 < .14 or min(c[3, 1] - c[0, 1], c[2, 1] - c[1, 1]) < .07 or c[2:, 1].max() < foot((x0 + x1) / 2): continue
            mid = c.mean(0); sign = np.sign(c - mid); lean = along * sign[:, :1] + UP * sign[:, 1:]; hue, tone, push = FIELD[rnd.integers(len(FIELD))], rnd.uniform(.86, 1.10), rnd.uniform(.06, .12)
            rows = [[spot(q) for q in c - sign * .010], [spot(q) + n * push for q in c - sign * (.05, .045) + rnd.uniform(-.022, .022, (4, 2))]]
            m.grid(rows, [n * .4 + lean, n + lean * .45], (STONE, hue), tone=[[tone * .62] * 4, [tone] * 4], ring=True); m.fan(rows[1], n + lean * .45, (STONE, hue), tone=tone)
        y += high; wave = (lambda x, f=f, g=g: .05 * np.sin(f * x + g))


# ---------------------------------------------------------------------------------------------------- colliders, markers, file
def solids():
    got = {"deck-colonly": Mesh()}; aa = [EAST + j * STEP / 2 for j in range(137)]
    got["deck-colonly"].grid([[at(a, -EDGE), at(a, EDGE)] for a in aa], UP, WHITE)
    for i, (name, a0, z) in enumerate((("east", EAST, 1), ("west", WEST, -1))):
        new = lambda part: got.setdefault(f"{part}_{name}-convcolonly", Mesh()); up = head(i)[1]; tip, foot = axis(i, TIP_Y), axis(i, PAD_Y[i]); L = np.linalg.norm(tip - foot)
        new("mast").tube([tip - up * u for u in (-.1, 9, 9 + (L - 9) * .45, L)], [.19, .42, .47, .24], WHITE, 8, "ab")
        new("pad").lathe(foot, [(0, PAD_Y[i]), (.66, PAD_Y[i]), (.66, PAD_Y[i] - SUNK[i]), (0, PAD_Y[i] - SUNK[i])], WHITE, 10)
        def box(part, d0, d1, s0, s1, top): mid = at(a0 + z * (d0 + d1) / 2 / R, (s0 + s1) / 2) * (1, 0, 1); new(part).bar([(mid + UP * y, west(a0) * (d1 - d0) / 2, out(a0) * (s1 - s0) / 2) for y in (BOTTOM[i], deck_y(a0) + top)], WHITE, .02, True)
        box("anchor", .06, 2.35, 2.16, 3.75, (-.1, -.27)[i]); box("abutment", 0, 3.0, -2.55, 2.55, -.36)
        a = MAST_A[i]; new("stay").bar([(stay(i) + UP * y + out(a) * .12, west(a) * .52, out(a) * .42) for y in (-2.3, .1)], WHITE, .02, True)
    return got


def markers():
    got = {"front_reference": at(0, TIP_S, -deck_y(0)), "deck_line_a": at(EAST, 0, RAIL_Y), "deck_line_b": at(WEST, 0, RAIL_Y)}
    return got | {f"deck_light_{n}_{z}": at(EAST + (WEST - EAST) * (n / 3 + .5) / 8, z * 1.92, .98) for n in range(0, 24, 3) for z in (-1, 1)}


def glb(path, meshes, hidden, spots):
    blob, views, acc, nodes, mm = bytearray(), [], [], [], []
    def put(data, kind, comp, target, **more):
        raw = data.tobytes(); views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target}); blob.extend(raw + b"\0" * (-len(raw) % 4))
        acc.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(data), "type": kind, **more}); return len(acc) - 1
    for name, q in [*meshes.items(), *hidden.items()]:
        v, i = q.data(); p = v[:, :3].astype("<f4"); att = {"POSITION": put(p, "VEC3", 5126, 34962, min=p.min(0).tolist(), max=p.max(0).tolist())}
        if name in meshes:
            for key, cols, kind in (("NORMAL", slice(3, 6), "VEC3"), ("TEXCOORD_0", slice(6, 8), "VEC2"), ("TEXCOORD_1", slice(8, 10), "VEC2")): att[key] = put(v[:, cols].astype("<f4"), kind, 5126, 34962)
            c = v[:, 10:] if v.shape[1] == 14 else np.c_[v[:, 10:], np.full(len(v), 255.)]; att["COLOR_0"] = put(np.uint8(np.clip(c + .5, 0, 255)), "VEC4", 5121, 34962, normalized=True)
        mm.append({"name": name, "primitives": [{"attributes": att, "indices": put(i.astype("<u4").ravel(), "SCALAR", 5125, 34963)}]}); nodes.append({"name": name, "mesh": len(mm) - 1})
    nodes += [{"name": name, "translation": [round(float(x), 5) for x in q]} for name, q in spots.items()]
    js = json.dumps({"asset": {"version": "2.0", "generator": "assets-src/landmarks/liberty_2026.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": mm,
                     "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def build(low=False):
    m, w = Mesh(), Wires()
    deck(m, low); railing(m, w, low); frames(m, w, low); masts(m, w, low); abutments(m, low)
    return {"liberty_bridge": m, "liberty_wires": w}


if __name__ == "__main__":
    folder = Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)
    for name, low in (("liberty_bridge", False), ("liberty_bridge_lod1", True)):
        got = build(low); file = folder / f"{name}.glb"; glb(file, got, {} if low else solids(), {} if low else markers())
        print(name, {k: sum(len(i) for i in q.i) for k, q in got.items()}, f"{file.stat().st_size / 1024:.0f} KB")
