#!/usr/bin/env python3
"""The fish of the Reedy and the ponds, small and round, each with its own coat (game/interact/fishing/).

One body plan: a loft with a painted side, fins cut from the same sheet, two eyes. A species is a silhouette, a set of
fins and a painter. The crayfish, the turtle, the bullfrog and what else hangs on a hook are in build_finds.py.
Fish look along +X, their back is +Y, and they are one unit long from the lips to the tip of the tail.

  python3 assets-src/fishing/build_fish.py            # writes art/fish.glb and art/fish_paint.png
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.interpolate import PchipInterpolator
sys.path.insert(0, os.path.dirname(__file__))
from solids import *
from paint import *

R = os.path.realpath(os.path.join(os.path.dirname(__file__), "../.."))
ART = os.path.join(R, "game/interact/fishing/art")
CW, CH, COLS, ROWS = 512, 256, 4, 6
BODY_H = 168
BOX = {"dorsal": (4, 176, 164, 76), "tail": (176, 176, 116, 76), "anal": (300, 176, 76, 76), "pect": (384, 176, 64, 76), "eye": (456, 180, 52, 52)}
S = 2                                        # painted twice as large, then averaged
sheet = np.ones((CH * ROWS * S, CW * COLS * S, 4), np.float32)
sheet[..., 3] = .45
_cells = {}


def cell(name):
    if name not in _cells: _cells[name] = len(_cells)
    k = _cells[name]
    return (k % COLS) * CW, (k // COLS) * CH


def uv_in(name, box, u, v):
    """u, v in 0..1 inside a box of the cell, a pixel away from its edge"""
    cx, cy = cell(name)
    x, y, w, h = box
    return np.stack([(cx + x + 1.5 + u * (w - 3)) / (CW * COLS), (cy + y + 1.5 + v * (h - 3)) / (CH * ROWS)], -1)


def put(name, box, img, gloss=None):
    cx, cy = cell(name)
    x, y, w, h = [int(q) * S for q in box]
    sheet[cy * S + y:cy * S + y + h, cx * S + x:cx * S + x + w, :3] = np.clip(img, 0, 1)
    if gloss is not None: sheet[cy * S + y:cy * S + y + h, cx * S + x:cx * S + x + w, 3] = gloss


def field(box):
    w, h = int(box[2]) * S, int(box[3]) * S
    u, v = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h)
    return u, v


# --- silhouettes: t along the body (0 lips, 1 root of the tail) -> back, belly, half width --------------------------------
SHAPES = {
    #            t      0     .05    .12    .22    .35    .50    .65    .80    .92   1.0
    "sunfish": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
                [.012, .062, .118, .178, .222, .226, .186, .112, .062, .056],
                [-.030, -.078, -.122, -.168, -.200, -.202, -.172, -.106, -.058, -.052],
                [.022, .056, .082, .106, .120, .112, .086, .052, .028, .020]),
    "crappie": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
                [.006, .044, .084, .138, .196, .216, .186, .112, .060, .054],
                [-.028, -.070, -.108, -.152, -.190, -.200, -.176, -.108, -.056, -.050],
                [.024, .054, .076, .094, .104, .100, .080, .050, .026, .018]),
    "bass": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
             [.018, .052, .086, .124, .154, .158, .134, .086, .056, .052],
             [-.056, -.090, -.116, -.142, -.160, -.156, -.128, -.080, -.052, -.048],
             [.040, .070, .092, .108, .116, .110, .086, .052, .030, .022]),
    "perch": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
              [.004, .038, .072, .116, .150, .148, .118, .074, .046, .042],
              [-.022, -.054, -.080, -.106, -.126, -.124, -.104, -.066, -.042, -.038],
              [.022, .050, .068, .084, .092, .086, .068, .042, .024, .018]),
    "shiner": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
               [.012, .034, .060, .096, .128, .132, .106, .066, .044, .042],
               [-.008, -.040, -.072, -.112, -.146, -.148, -.118, -.070, -.042, -.038],
               [.018, .040, .056, .070, .078, .074, .058, .036, .022, .016]),
    "slim": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
             [.010, .036, .060, .084, .098, .096, .080, .056, .042, .040],
             [-.018, -.046, -.066, -.086, -.100, -.100, -.084, -.056, -.040, -.036],
             [.022, .046, .062, .074, .078, .072, .058, .038, .024, .018]),
    "chub": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
             [.016, .060, .094, .116, .124, .118, .098, .070, .052, .048],
             [-.034, -.066, -.086, -.104, -.116, -.114, -.096, -.066, -.048, -.044],
             [.034, .070, .090, .098, .096, .088, .070, .046, .028, .022]),
    "carp": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
             [.010, .050, .092, .144, .188, .182, .144, .092, .062, .058],
             [-.034, -.066, -.094, -.128, -.152, -.154, -.132, -.086, -.056, -.052],
             [.032, .062, .086, .110, .124, .118, .092, .056, .034, .026]),
    "cat": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
            [.014, .048, .078, .110, .128, .114, .092, .066, .050, .046],
            [-.036, -.066, -.086, -.112, -.132, -.126, -.098, -.066, -.046, -.042],
            [.062, .100, .116, .118, .108, .090, .066, .042, .026, .020]),
    "bullhead": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
                 [.016, .050, .082, .118, .136, .126, .106, .084, .068, .064],
                 [-.040, -.074, -.096, -.122, -.140, -.134, -.112, -.084, -.064, -.060],
                 [.082, .126, .142, .138, .122, .102, .078, .054, .034, .026]),
    "mosquito": ([0, .05, .12, .22, .35, .50, .65, .80, .92, 1.0],
                 [.028, .046, .066, .092, .114, .118, .098, .076, .066, .064],
                 [-.004, -.050, -.090, -.138, -.182, -.176, -.116, -.072, -.058, -.056],
                 [.034, .066, .086, .106, .116, .102, .066, .040, .028, .022]),
}


class Body:
    def __init__(self, shape, length=.80, fat=1.0, deep=1.0, belly=1.0, mouth=.75, gape=.62):
        t, top, bot, wid = [np.array(a) for a in SHAPES[shape]]
        self.top = PchipInterpolator(t, top * deep); self.bot = PchipInterpolator(t, bot * deep * np.where(t > .1, belly, 1)); self.wid = PchipInterpolator(t, wid * fat)
        self.L, self.mouth, self.gape = length, mouth, gape

    def at(self, t, v, side=1.0, out=0.0):
        """a point on the skin: v 0 is the back, 1 the belly"""
        t, v = np.asarray(t, float), np.asarray(v, float)
        a, b, w = self.top(t), self.bot(t), self.wid(t)
        ph = v * np.pi
        y = (a + b) / 2 + (a - b) / 2 * np.cos(ph)
        z = w * np.sin(ph) ** .86 * side
        n = np.stack([np.zeros_like(y), np.cos(ph) / np.maximum((a - b) / 2, 1e-4), np.sin(ph) * side / np.maximum(w, 1e-4)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        return np.stack([.5 - t * self.L, y, z], -1) + n * out

    def mesh(self, name, n=30, m=12):
        t = np.concatenate([[0, .012, .03], np.linspace(.055, 1, n - 3)])
        v = np.linspace(0, 1, m)
        parts = []
        for side in (1.0, -1.0):
            T, V = np.meshgrid(t, v, indexing="ij")
            pos = self.at(T, V, side)
            lip = T < .001
            mid = np.array([.5, (self.top(0) + self.bot(0)) / 2, 0])
            pos[lip] = mid + (pos[lip] - mid) * self.mouth
            parts.append(part(pos.reshape(-1, 3), grid(len(t), m, side > 0), uv_in(name, (0, 0, CW, BODY_H), T.ravel(), V.ravel()), "#ffffff", 1.0))
            # the open mouth: in from the lips, dark
            ring = pos[0]
            inner = mid + (ring - mid) * self.gape + np.array([-.012, 0, 0])
            deep = np.tile(mid + np.array([-.05, 0, 0]), (m, 1))
            c = np.concatenate([np.tile(hexed("#e9b9a4", 1), (m, 1)), np.tile(hexed("#6b3230", 1), (m, 1)), np.tile(hexed("#3b1a1c", 1), (m, 1))])
            parts.append(part(np.concatenate([ring + np.array([.004, 0, 0]), inner, deep]), grid(3, m, side < 0), None, c))
        # the end of the tail root, closed
        e = [self.at(np.full(m, 1.0), v, s) for s in (1.0, -1.0)]
        for s, q in zip((1, -1), e):
            c = q.mean(0) * np.array([1, 1, 0])
            i = np.arange(m - 1)
            tri = np.stack([np.full(m - 1, m), i, i + 1], 1)
            parts.append(part(np.concatenate([q, [c]]), tri if s < 0 else tri[:, ::-1], uv_in(name, (0, 0, CW, BODY_H), np.full(m + 1, .995), np.append(v, .5)), "#ffffff", 1.0))
        return join(*parts)


def fin(name, box, base, tip, rows=4, bow=0.0, u=None):
    """a sheet between two edges; bow bends it to one side"""
    base, tip = np.asarray(base, float), np.asarray(tip, float)
    n = len(base)
    r = np.linspace(0, 1, rows)
    pos = np.stack([base + (tip - base) * k + np.array([0, 0, bow * np.sin(k * np.pi * .5) * .5]) for k in r])
    u = np.linspace(0, 1, n) if u is None else u
    U, V = np.meshgrid(u, 1 - r)
    return part(pos.reshape(-1, 3), grid(rows, n), uv_in(name, BOX[box], U.ravel(), V.ravel()), "#ffffff", 1.0)


def back_fin(name, b, box, t0, t1, tops, sweep=.05, n=15, under=False, spines=0.0):
    s = np.linspace(0, 1, n)
    t = t0 + (t1 - t0) * s
    h = PchipInterpolator(*zip(*tops))(s)
    if spines: h = h * (1 - spines * (np.arange(n) % 2) * (s < .55))
    root = b.at(t, np.full(n, 1.0 if under else 0.0), 1.0, -.006)
    root[:, 2] = 0
    d = np.stack([-sweep * (.4 + s) * np.ones(n), (-1 if under else 1) * np.ones(n), np.zeros(n)], 1)
    return fin(name, box, root, root + d * h[:, None], 4)


def tail_fin(name, b, long=.2, tall=.17, fork=.35, n=13, round_=0.0):
    a = np.linspace(-1, 1, n)
    root = np.stack([np.full(n, .5 - b.L + .012), (b.top(1.0) + b.bot(1.0)) / 2 + a * (b.top(1.0) - b.bot(1.0)) * .46, np.zeros(n)], 1)
    reach = 1 - fork * (1 - np.abs(a) ** 1.25) - round_ * np.abs(a) ** 2.2
    tip = np.stack([.5 - b.L - long * reach, a * tall * (1 - .10 * np.abs(a) ** 6), np.zeros(n)], 1)
    return fin(name, "tail", root, tip, 5)


def side_fins(name, b, t=.33, v=.62, long=.14, wide=.075, out=.055, box="pect", down=.35):
    parts = []
    for side in (1.0, -1.0):
        n = 7
        a = np.linspace(-1, 1, n)
        c = b.at(t, v, side, -.004)
        root = c + np.stack([a * .006, a * .020, np.zeros(n)], 1)
        tip = c + np.stack([-long * (1 - .22 * a ** 2), -long * down + a * wide, np.full(n, side * out)], 1)
        parts.append(fin(name, box, root, tip, 4, side * .03))
    return join(*parts)


def belly_fins(name, b, t=.42, long=.10, wide=.05, box="pect"):
    parts = []
    for side in (1.0, -1.0):
        n = 5
        a = np.linspace(-1, 1, n)
        c = b.at(t, .90, side, -.004)
        root = c + np.stack([a * .018, np.zeros(n), np.zeros(n)], 1)
        tip = c + np.stack([-long * .75 + a * wide * .8, np.full(n, -long * .62) + a * .012, np.full(n, side * .035)], 1)
        parts.append(fin(name, box, root, tip, 3))
    return join(*parts)


def eyes(name, b, t=.155, v=.33, r=.036, flat=.62, out=-.35):
    parts = []
    for side in (1.0, -1.0):
        c = b.at(t, v, side, r * flat * out)
        e = ball((0, 0, 0), (r, r, r * flat), "#ffffff", 1.0, 15, 11, rot((1, 0, 0), np.pi / 2))
        # the sheet's eye, laid on from the side
        q = e["pos"] / np.array([r, r, r * flat])
        e["uv"] = uv_in(name, BOX["eye"], .5 - q[:, 0] * .47, .5 - q[:, 1] * .47)
        parts.append(moved(e, c))
    return join(*parts)


def whiskers(b, spots_, col="#4c4a42", thick=.0060):
    """[(t, v, [dx, dy, dz], [dx, dy, dz] ...)] soft feelers, both sides"""
    parts = []
    for t, v, *way in spots_:
        for side in (1.0, -1.0):
            p0 = b.at(t, v, side, -.004)
            pts = [p0] + [p0 + np.array(w) * np.array([1, 1, side]) for w in way]
            k = np.linspace(0, 1, 8)
            c = PchipInterpolator(np.linspace(0, 1, len(pts)), np.array(pts), axis=0)(k)
            parts.append(tube(c, thick * (1 - .78 * k), col, .7, 5))
    return join(*parts)


# --- paint ------------------------------------------------------------------------------------------------------------
def coat(name, b, stops, extra=None, fins=None, eye=("#c99a3a", "#17130f"), cheek=.25, gill=True, smile=(.10, .62), lid=None, shine=.10, eye_kw=None):
    box = (0, 0, CW, BODY_H)
    t, v = field(box)
    x, y = t * b.L, v * (b.top(np.clip(t, 0, 1)) - b.bot(np.clip(t, 0, 1))) * 1.25
    img = ramp(v, stops)
    if extra: img = extra(img, t, v, x, y)
    if gill:
        edge = .262 + .040 * np.sin(np.clip((v - .12) / .8, 0, 1) * np.pi)
        inside = (v > .16) & (v < .93)
        img = mix(img, img * .62, np.exp(-((t - edge) / .0055) ** 2) * inside * .75)
        img = mix(img, img * 1.10 + .02, (step(edge - .06, edge - .006, t) * (t < edge)) * inside * .5)
    if smile:
        m = seg(t, v, (0, .56), (smile[0], smile[1]), .0085)
        img = mix(img, img * .42, m * .9)
        img = mix(img, np.ones(3), (1 - step(.0, .030, t)) * .22)
    img = mix(img, np.ones(3), np.exp(-((v - .20) / .055) ** 2) * shine * step(.03, .2, t))         # the wet light along the back
    put(name, box, img, .60)
    f = {"dorsal": ("#8c8a55", "#5d5c36"), "tail": None, "anal": None, "pect": None}
    f.update(fins or {})
    for k in ("dorsal", "tail", "anal", "pect"):
        spec = f[k] or f["dorsal"]
        fin_paint(name, k, *spec)
    eye_paint(name, *eye, **(eye_kw or {}))


def fin_paint(name, box, light, dark, rays=11, edge=None, dots=None, root=None):
    u, v = field(BOX[box])
    img = ramp(1 - v, [(0, dark), (.75, light)])
    line = np.abs(((u + (1 - v) * (.10 if box != "tail" else 0) * 0) * rays) % 1 - .5)
    if box == "tail" or box == "pect": line = np.abs(((u - .5) * (.72 + .28 * v) * rays) % 1 - .5)
    img = mix(img, rgb(dark), (1 - step(.02, .16, .5 - line)) * .55)
    if root: img = mix(img, rgb(root), step(.45, 1.0, v))
    if dots: img = mix(img, rgb(dots[0]), spots(u * BOX[box][2] / 76, v, dots[1], dots[2], 5))
    if edge: img = mix(img, rgb(edge), 1 - step(.05, .16, v))
    put(name, BOX[box], img, .55)


def eye_paint(name, iris, pupil="#17130f", rim="#241c16", big=.56, lid=None, lid_at=.30, tilt=0.0, light=True):
    u, v = field(BOX["eye"])
    d = np.hypot(u - .5, v - .5) * 2
    img = np.broadcast_to(rgb(rim), u.shape + (3,)).copy()
    img = mix(img, ramp(v, [(0, iris), (1, "#fff0c8")]) * .5 + rgb(iris) * .5, 1 - step(.84, .90, d))
    img = mix(img, rgb(pupil), 1 - step(big - .05, big + .05, d))
    if light:
        img = mix(img, np.ones(3), oval(u, v, (.385, .345), (.105, .115)))
        img = mix(img, np.ones(3), oval(u, v, (.60, .64), (.045, .05)) * .75)
    gloss = np.full(u.shape, 1.0)
    if lid:                                   # half an eyelid makes a face out of an eye
        w = v - (lid_at + tilt * (u - .5))
        img = mix(img, rgb(lid), 1 - step(-.012, .012, w))
        img = mix(img, rgb(lid) * .55, np.exp(-(w / .022) ** 2))
    put(name, BOX["eye"], img, gloss)


def ear(img, t, v, at=(.292, .43), r=(.030, .085), col="#16161c", edge=None, turn=0.0):
    if edge: img = mix(img, rgb(edge), oval(t, v, (at[0] + .010, at[1]), (r[0] + .012, r[1] + .035), .15, turn))
    return mix(img, rgb(col), oval(t, v, at, r, .14, turn))


MODELS = {}


def sun_family(name, b, dorsal=.105, **kw):
    return join(b.mesh(name), eyes(name, b, .150, .345, kw.get("eye", .054)),
                back_fin(name, b, "dorsal", .33, .86, [(0, .035), (.12, dorsal * .72), (.45, dorsal * .74), (.56, dorsal * .70), (.75, dorsal * 1.12), (.92, dorsal * .95), (1, .02)], .45, 17, False, .16),
                back_fin(name, b, "anal", .60, .87, [(0, .03), (.2, dorsal * .62), (.65, dorsal * .98), (.9, dorsal * .8), (1, .02)], .5, 11, True, .12),
                tail_fin(name, b, .20, .150, .26), side_fins(name, b, .33, .58, .155, .060), belly_fins(name, b, .40, .135, .045))


def redbreast():
    n = "redbreast_sunfish"; b = Body("sunfish", .80, 1.12, .94)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#7fb2b4"), scales(x, y, .030) * .34 * step(.24, .34, t))
        wav = stroke(t, v, [(.03, .50), (.09, .47), (.15, .52), (.24, .49)], .012) + stroke(t, v, [(.05, .63), (.12, .60), (.20, .65), (.25, .62)], .011) + stroke(t, v, [(.06, .75), (.14, .73), (.22, .77)], .010)
        img = mix(img, rgb("#5fc0cf"), np.clip(wav, 0, 1) * .85)
        img = mix(img, rgb("#e2572a"), oval(t, v, (.33, .98), (.24, .32), .5) * .95)
        return ear(img, t, v, (.318, .42), (.052, .060))
    coat(n, b, [(.0, "#56603a"), (.30, "#7d8a4c"), (.62, "#b9a95c"), (.86, "#eda03f")], x, {"dorsal": ("#b9a45a", "#75703d"), "tail": ("#cf8d49", "#7c6a3b"), "anal": ("#e59a48", "#9c6d36"), "pect": ("#ecc27a", "#b98b48")}, ("#c5502b",))
    MODELS[n] = sun_family(n, b)


def bluegill():
    n = "bluegill"; b = Body("sunfish", .79, 1.12, 1.10)
    def x(img, t, v, x, y):
        bars = np.zeros_like(t)
        for k in range(6): bars = np.maximum(bars, np.exp(-((t - (.36 + k * .098 + .012 * np.sin(v * 5 + k))) / .021) ** 2))
        img = mix(img, rgb("#2f4660"), bars * (1 - step(.60, .88, v)) * .62)
        img = mix(img, rgb("#9ab5c9"), scales(x, y, .032) * .28 * step(.26, .36, t))
        img = mix(img, rgb("#4f86c4"), oval(t, v, (.12, .82), (.17, .26), .55) * .85)
        img = mix(img, rgb("#f08a35"), oval(t, v, (.36, 1.0), (.17, .28), .5) * .95)
        return ear(img, t, v, (.296, .40), (.034, .078), "#101420")
    coat(n, b, [(.0, "#3d4f4c"), (.28, "#5f7a78"), (.60, "#8e9b86"), (.88, "#dcae62")], x, {"dorsal": ("#7d8a78", "#46565a"), "tail": ("#8b9684", "#55625f"), "anal": ("#8f8f80", "#4f5a63"), "pect": ("#d8c08a", "#94865c")}, ("#8a3f2c",))
    MODELS[n] = sun_family(n, b, .115)


def redear():
    n = "redear_sunfish"; b = Body("sunfish", .80, 1.15, 1.02)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#4e5a34"), spots(x, y, .036, .010, 9) * .62 * (1 - step(.62, .85, v)) * step(.26, .32, t))
        img = mix(img, rgb("#6b7442"), spots(x, y, .030, .007, 19) * .6 * (t < .26) * step(.25, .35, v))
        return ear(img, t, v, (.294, .41), (.026, .068), "#191a1c", "#e23d25")
    coat(n, b, [(.0, "#68733f"), (.30, "#98a15a"), (.62, "#cfc583"), (.88, "#f0dc8c")], x, {"dorsal": ("#b4b271", "#7c7f49"), "tail": ("#b9b577", "#83844f"), "anal": ("#d1c786", "#97925a"), "pect": ("#e4d79b", "#a89f64")}, ("#8d5a2a",))
    MODELS[n] = sun_family(n, b, .10)


def warmouth():
    n = "warmouth"; b = Body("sunfish", .80, 1.30, .88, 1, .95, .72)
    def x(img, t, v, x, y):
        m = noise(x * 26, y * 26, 3) * .6 + noise(x * 60, y * 60, 4) * .4
        img = mix(img, rgb("#3f2d1d"), step(.50, .68, m) * .72 * (1 - step(.80, .98, v)))
        rays = stroke(t, v, [(.17, .38), (.27, .33)], .012) + stroke(t, v, [(.17, .44), (.275, .52)], .013) + stroke(t, v, [(.16, .48), (.245, .70)], .012)
        img = mix(img, rgb("#4a2f22"), np.clip(rays, 0, 1) * .85)
        return ear(img, t, v, (.292, .43), (.022, .055), "#221a17", "#c9a44e")
    coat(n, b, [(.0, "#594527"), (.35, "#8a6e3c"), (.70, "#b79551"), (.92, "#ddbf74")], x, {"dorsal": ("#a18449", "#5b4527", 11, None, ("#4b371f", .17, .045)), "tail": ("#a3864b", "#5e482a", 11, None, ("#4b371f", .17, .045)), "anal": ("#a88b4f", "#604a2b"), "pect": ("#c3a566", "#83683c")}, ("#a92f1f",), smile=(.165, .68))
    MODELS[n] = sun_family(n, b, .10)


def bass_family(n, b, big=1.0, eye=.046, eye_t=.165):
    return join(b.mesh(n, 32, 13), eyes(n, b, eye_t, .29, eye),
                back_fin(n, b, "dorsal", .34, .58, [(0, .025), (.18, .072), (.5, .080), (.85, .048), (1, .030)], .55, 11, False, .20),
                back_fin(n, b, "dorsal", .585, .82, [(0, .040), (.25, .108), (.65, .100), (1, .022)], .5, 9),
                back_fin(n, b, "anal", .66, .84, [(0, .03), (.3, .090), (.7, .080), (1, .02)], .5, 8, True),
                tail_fin(n, b, .185, .138, .22), side_fins(n, b, .34, .62, .125, .052), belly_fins(n, b, .37, .10, .042))


def bass_coat(n, b, old=False, **kw):
    def x(img, t, v, x, y):
        img = mix(img, rgb("#dfe6b4"), scales(x, y, .024) * .20 * step(.27, .36, t))
        wob = .50 + .035 * np.sin(t * 34) + .02 * np.sin(t * 71)
        blot = np.exp(-((v - wob) / (.050 + .020 * np.sin(t * 52))) ** 2) * step(.05, .30, t)
        img = mix(img, rgb("#26331f"), np.clip(blot, 0, 1) * .88)
        img = mix(img, rgb("#3a4a28"), spots(x, y, .042, .009, 7) * .55 * (v < .46) * step(.27, .32, t))
        img = mix(img, rgb("#33402a"), stroke(t, v, [(.06, .56), (.15, .50), (.25, .47)], .016) * .7)
        if old:
            img = mix(img, rgb("#f1efda"), oval(t, v, (.052, .485), (.060, .040), .4, .5) * .80)       # the white moustache of an old gentleman
            img = mix(img, rgb("#c9cdb0"), stroke(t, v, [(.52, .24), (.60, .36)], .010) * .7)
            img = mix(img, rgb("#c9cdb0"), stroke(t, v, [(.545, .22), (.625, .33)], .007) * .6)
        return img
    coat(n, b, [(.0, "#3f5527"), (.26, "#6a8a3b"), (.52, "#9dae5c"), (.76, "#eceacb"), (1, "#faf6e4")], x,
         {"dorsal": ("#8ea05c", "#4f6331"), "tail": ("#93a264", "#4e6232"), "anal": ("#a9b27d", "#66763f"), "pect": ("#cfd0a0", "#8d9362")}, ("#b98a2c",), smile=(.200, .70), **kw)


def bass():
    n = "largemouth_bass"; b = Body("bass", .815, 1.10, 1.02, 1, 1.0, .78)
    bass_coat(n, b)
    MODELS[n] = bass_family(n, b)


def bartholomew():
    n = "bartholomew"; b = Body("bass", .825, 1.42, 1.22, 1.22, 1.06, .84)
    bass_coat(n, b, True, eye_kw={"lid": "#6f8a42", "lid_at": .40, "tilt": .16})
    MODELS[n] = join(bass_family(n, b, 1, .047, .165))


def crappie():
    n = "black_crappie"; b = Body("crappie", .79, 1.12, 1.02)
    def x(img, t, v, x, y):
        m = spots(x, y, .023, .0085, 11, .48, .72) * (1 - step(.70, .98, v) * .75)
        img = mix(img, rgb("#1d2420"), m * .86 * step(.10, .20, t))
        return mix(img, rgb("#2c3630"), (1 - step(.04, .22, v)) * .55)
    d = ("#c9cdb8", "#7c8474", 13, None, ("#252c27", .16, .052))
    coat(n, b, [(.0, "#4c5a49"), (.22, "#93a08a"), (.55, "#d5d9c6"), (.9, "#f4f3e6")], x, {"dorsal": d, "tail": d, "anal": d, "pect": ("#e3e2cf", "#a7ab98")}, ("#c6a440",))
    MODELS[n] = join(b.mesh(n), eyes(n, b, .135, .36, .054),
                     back_fin(n, b, "dorsal", .40, .84, [(0, .03), (.25, .095), (.55, .150), (.8, .150), (1, .02)], .5, 15, False, .10),
                     back_fin(n, b, "anal", .46, .86, [(0, .03), (.25, .095), (.55, .145), (.8, .145), (1, .02)], .5, 13, True, .08),
                     tail_fin(n, b, .205, .145, .22), side_fins(n, b, .33, .60, .14, .05), belly_fins(n, b, .36, .115, .04))


def perch():
    n = "yellow_perch"; b = Body("perch", .81, 1.12, 1.08)
    def x(img, t, v, x, y):
        for k in range(6):
            c = .335 + k * .108
            w = (.026 if k % 2 == 0 else .020) * (1.15 - .75 * np.clip(v, 0, 1))
            img = mix(img, rgb("#3f4b22"), np.exp(-((t - c - .008 * np.sin(v * 6)) / w) ** 4) * (1 - step(.62, .82, v)) * .90)
        return mix(img, rgb("#dfc968"), scales(x, y, .022) * .22 * step(.27, .36, t))
    o = ("#f0893a", "#c5601f")
    coat(n, b, [(.0, "#5b612b"), (.22, "#a89a36"), (.52, "#e2bf49"), (.80, "#f6e39d"), (1, "#fdf6dc")], x, {"dorsal": ("#a5a058", "#5c6033"), "tail": ("#c4a857", "#85713a"), "anal": o, "pect": o}, ("#cfae3c",))
    MODELS[n] = join(b.mesh(n), eyes(n, b, .145, .34, .050),
                     back_fin(n, b, "dorsal", .30, .565, [(0, .03), (.2, .105), (.5, .110), (.85, .060), (1, .02)], .5, 13, False, .18),
                     back_fin(n, b, "dorsal", .60, .82, [(0, .03), (.2, .088), (.6, .070), (1, .02)], .5, 8),
                     back_fin(n, b, "anal", .66, .82, [(0, .03), (.3, .082), (.7, .066), (1, .02)], .5, 7, True),
                     tail_fin(n, b, .19, .125, .38), side_fins(n, b, .33, .60, .12, .045), belly_fins(n, b, .37, .115, .042))


def cat_family(n, b, fork, whisk, eye=.037, dorsal=.105, anal=(.56, .86), whisk_col="#3f4244"):
    w = whisk
    feel = whiskers(b, [(.030, .50, [-.02, -.03, .10 * w], [-.13 * w, -.10 * w, .15 * w], [-.24 * w, -.10 * w, .13 * w]),
                        (.055, .16, [.02, .045, .02], [-.01, .085 * w, .035]),
                        (.060, .84, [.01, -.050 * w, .015], [-.05, -.085 * w, .035]),
                        (.060, .97, [.02, -.045 * w, .006], [-.03, -.075 * w, .012])], whisk_col, .0066)
    return join(b.mesh(n, 32, 13), eyes(n, b, .150, .26, eye), feel,
                back_fin(n, b, "dorsal", .30, .42, [(0, .03), (.25, dorsal), (.7, dorsal * .8), (1, .02)], .75, 7),
                back_fin(n, b, "dorsal", .80, .865, [(0, .008), (.45, .040), (1, .030)], 1.4, 5),
                back_fin(n, b, "anal", anal[0], anal[1], [(0, .02), (.3, .070), (.7, .075), (1, .02)], .45, 11, True),
                tail_fin(n, b, .19, .135, fork, 13, .12 if fork < .1 else 0.0), side_fins(n, b, .29, .70, .13, .045, .075), belly_fins(n, b, .50, .085, .036))


def channel_cat():
    n = "channel_catfish"; b = Body("cat", .81, 1.06, 1.06, 1, 1.0, .72)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#333d42"), spots(x, y, .070, .0082, 21, .45, .60) * .85 * (v < .62) * step(.24, .30, t))
        return mix(img, rgb("#c7d1cf"), stroke(t, v, [(.30, .44), (.6, .47), (1, .5)], .006) * .4)
    f = ("#8d9a9a", "#56646a", 10, "#4a565c")
    coat(n, b, [(.0, "#51616a"), (.28, "#74868b"), (.55, "#a5b1ac"), (.78, "#ecebdf"), (1, "#faf7ee")], x, {"dorsal": f, "tail": f, "anal": f, "pect": f}, ("#c8c096",), gill=False, smile=(.105, .60))
    MODELS[n] = cat_family(n, b, .52, 1.0)


def professor():
    n = "professor"; b = Body("cat", .83, 1.42, 1.26, 1.22, 1.06, .74)
    def x(img, t, v, x, y):
        m = noise(x * 14, y * 14, 8) * .6 + noise(x * 34, y * 34, 9) * .4
        img = mix(img, rgb("#3b464e"), step(.46, .66, m) * .55 * (1 - step(.55, .75, v)))
        # pale rings round both eyes, joined over the nose: he looks as if he reads
        d = np.hypot((t - .150) / .056, (v - .26) / .135)
        img = mix(img, rgb("#f3ead0"), np.exp(-((d - 1) / .13) ** 2) * .98)
        img = mix(img, rgb("#f3ead0"), stroke(t, v, [(.104, .17), (.092, .0)], .008) * .95)
        img = mix(img, rgb("#f3ead0"), stroke(t, v, [(.205, .235), (.262, .20)], .0085) * .9)
        img = mix(img, rgb("#dfe0d2"), oval(t, v, (.05, .70), (.075, .16), .6) * .55)
        return img
    f = ("#7c8a8d", "#48555c", 10, "#3d484e")
    coat(n, b, [(.0, "#46535c"), (.28, "#64757c"), (.55, "#8f9c9a"), (.78, "#dcdccf"), (1, "#f1eee2")], x, {"dorsal": f, "tail": f, "anal": f, "pect": f}, ("#e6d9a4",), gill=False, smile=(.115, .60),
         eye_kw={"lid": "#5c6d75", "lid_at": .27, "tilt": -.10})
    MODELS[n] = cat_family(n, b, .40, 1.75, .040, .10, (.56, .86), "#e9e2cb")


def snail_bullhead():
    n = "snail_bullhead"; b = Body("bullhead", .82, 1.05, 1.0, 1, 1.0, .74)
    def x(img, t, v, x, y):
        m = noise(x * 20, y * 20, 13)
        img = mix(img, rgb("#6b5a2c"), step(.45, .75, m) * .45 * (1 - step(.55, .8, v)))
        return mix(img, rgb("#2c2417"), oval(t, v, (.36, .02), (.075, .10), .5) * .85)
    f = ("#a8935a", "#6f5f36", 10, "#2f281a")
    coat(n, b, [(.0, "#7a6a35"), (.30, "#a3904c"), (.60, "#cdbb7c"), (.82, "#f3ebcd"), (1, "#fbf6e4")], x, {"dorsal": f, "tail": f, "anal": f, "pect": f}, ("#d8c98a",), gill=False, smile=(.105, .58))
    MODELS[n] = cat_family(n, b, .06, .78, .038, .095, (.58, .84), "#4a3f26")


def carp():
    n = "common_carp"; b = Body("carp", .80, 1.10, 1.0, 1, 1.12, .66)
    def x(img, t, v, x, y):
        s = scales(x, y, .052, .15) * step(.25, .33, t)
        img = mix(img, rgb("#5a3f1c"), s * .85)
        return mix(img, rgb("#ffe3a0"), scales(x + .012, y, .052, .10) * .25 * step(.27, .33, t))
    coat(n, b, [(.0, "#6d5426"), (.30, "#a98236"), (.62, "#d9ae55"), (.90, "#f4dfa2")], x, {"dorsal": ("#96793f", "#5d4722"), "tail": ("#c07d42", "#7e4e28"), "anal": ("#cd8446", "#8d552c"), "pect": ("#cf9250", "#90602f")}, ("#dcae45",), smile=(.060, .64))
    MODELS[n] = join(b.mesh(n, 32, 13), eyes(n, b, .150, .33, .042),
                     whiskers(b, [(.030, .50, [.008, -.02, .018], [-.004, -.050, .026]), (.045, .62, [.004, -.025, .016], [-.018, -.058, .020])], "#a87c43", .0075),
                     back_fin(n, b, "dorsal", .34, .80, [(0, .035), (.10, .115), (.25, .082), (.8, .058), (1, .02)], .6, 17),
                     back_fin(n, b, "anal", .72, .84, [(0, .03), (.3, .095), (.8, .05), (1, .02)], .6, 7, True),
                     tail_fin(n, b, .21, .155, .46), side_fins(n, b, .32, .74, .13, .05), belly_fins(n, b, .46, .115, .045))


def minnow(n, b, eye=.040, dorsal=(.42, .56, .095), anal=(.60, .76, .085), tail=(.20, .115, .46), et=.120, ev=.38):
    return join(b.mesh(n), eyes(n, b, et, ev, eye),
                back_fin(n, b, "dorsal", dorsal[0], dorsal[1], [(0, .025), (.25, dorsal[2]), (.75, dorsal[2] * .62), (1, .018)], .6, 8),
                back_fin(n, b, "anal", anal[0], anal[1], [(0, .025), (.25, anal[2]), (.75, anal[2] * .62), (1, .018)], .6, 8, True),
                tail_fin(n, b, *tail), side_fins(n, b, .28, .66, .115, .038, .045), belly_fins(n, b, .45, .085, .034))


def golden_shiner():
    n = "golden_shiner"; b = Body("shiner", .80, 1.10, 1.10, 1, .85)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#b98a28"), scales(x, y, .028, .14) * .55 * step(.20, .28, t))
        dip = .46 + .26 * np.sin(np.clip((t - .2) / .8, 0, 1) * np.pi)
        return mix(img, rgb("#a87a20"), np.exp(-((v - dip) / .013) ** 2) * step(.2, .26, t) * .7)
    f = ("#f0c768", "#c18a33")
    coat(n, b, [(.0, "#8a7a34"), (.20, "#cfa53d"), (.50, "#f2cf66"), (.85, "#fdf0bf")], x, {"dorsal": f, "tail": f, "anal": ("#f2ad54", "#c97c2e"), "pect": f}, ("#e9c65a",), smile=(.045, .44), shine=.30)
    MODELS[n] = minnow(n, b, .050, (.45, .58, .100), (.60, .80, .092), (.205, .125, .46), .110, .36)


def bluehead_chub():
    n = "bluehead_chub"; b = Body("chub", .81, 1.10, 1.04, 1, 1.05, .68)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#7b5a2f"), scales(x, y, .030, .15) * .55 * step(.27, .36, t))
        img = mix(img, rgb("#e79a5e"), np.exp(-((v - .52) / .085) ** 2) * step(.26, .40, t) * .85)
        head = 1 - step(.225, .285, t + .02 * np.sin(v * 7))
        img = mix(img, ramp(v, [(0, "#4b6c9c"), (.55, "#6f97c4"), (1, "#c5d6e0")]), head)
        bump = spots(x, y, .030, .0062, 31, .30, .85, .2) * (v < .34) * (t > .035) * (t < .20)
        return mix(img, rgb("#fbf7e6"), bump)
    f = ("#f0a35e", "#c06f36")
    coat(n, b, [(.0, "#6d6336"), (.30, "#a08b4c"), (.62, "#d9c188"), (.88, "#f6ead0")], x, {"dorsal": f, "tail": f, "anal": f, "pect": ("#f4bd7f", "#cb8748")}, ("#e2c98c",), smile=(.065, .60))
    MODELS[n] = minnow(n, b, .044, (.42, .55, .095), (.63, .75, .080), (.19, .115, .38), .145, .36)


def yellowfin_shiner():
    n = "yellowfin_shiner"; b = Body("slim", .79, 1.10, 1.08, 1, .85)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#a93a2c"), scales(x, y, .028, .14) * .35 * step(.2, .28, t))
        return mix(img, rgb("#3a2a2c"), np.exp(-((v - .49) / .050) ** 2) * step(.10, .28, t) * .80)
    f = ("#ffe066", "#e0a92c")
    coat(n, b, [(.0, "#7c4a35"), (.25, "#cd5a3f"), (.55, "#f07f62"), (.85, "#fbe0d0")], x, {"dorsal": f, "tail": f, "anal": f, "pect": f}, ("#f1dc9a",), smile=(.050, .52), shine=.22)
    MODELS[n] = minnow(n, b, .054, (.46, .58, .105), (.62, .77, .098), (.205, .115, .44), .115, .38)


def jumprock():
    n = "striped_jumprock"; b = Body("slim", .82, 1.10, 1.06, 1, .70)
    def x(img, t, v, x, y):
        for k in range(6): img = mix(img, rgb("#4e3a22"), np.exp(-((v - (.10 + k * .092)) / .016) ** 2) * step(.24, .34, t) * (.85 - k * .07))
        return img
    f = ("#d98f55", "#9b5f33")
    coat(n, b, [(.0, "#6a5430"), (.34, "#a58550"), (.66, "#dcc48f"), (.9, "#f8efd8")], x, {"dorsal": ("#b08a55", "#6f5230", 9, "#33281a"), "tail": f, "anal": f, "pect": f}, ("#d6b468",), smile=None)
    # a sucker's mouth sits under the snout
    lips = join(*[ball(b.at(.055, .97, s, .000) + np.array([0, -.008, s * .008]), (.020, .011, .018), "#eeb9a0", .6, 10, 7) for s in (1.0, -1.0)])
    MODELS[n] = join(minnow(n, b, .042, (.40, .55, .100), (.74, .83, .088), (.19, .118, .40), .135, .34), lips)


def mosquitofish():
    n = "eastern_mosquitofish"; b = Body("mosquito", .76, 1.10, 1.02, 1, .80)
    def x(img, t, v, x, y):
        img = mix(img, rgb("#4f5748"), scales(x, y, .036, .13) * .60 * step(.22, .30, t))
        img = mix(img, rgb("#2b2f2c"), stroke(t, v, [(.125, .46), (.150, .66)], .017) * .85)     # the tear under the eye
        return mix(img, rgb("#3c3a34"), oval(t, v, (.47, .74), (.075, .10), .5) * .45)
    f = ("#cfd0b6", "#8e927a", 9, None, ("#3d423a", .24, .05))
    coat(n, b, [(.0, "#6f775e"), (.30, "#a3ab8d"), (.62, "#d5d8c0"), (.88, "#f6f4e4")], x, {"dorsal": f, "tail": f, "anal": ("#d9d9c2", "#9a9d86"), "pect": ("#e2e1cd", "#a9ab95")}, ("#d3cf9c",), smile=(.030, .30), shine=.2)
    MODELS[n] = join(b.mesh(n), eyes(n, b, .125, .33, .066),
                     back_fin(n, b, "dorsal", .60, .70, [(0, .03), (.4, .115), (1, .04)], .7, 7),
                     back_fin(n, b, "anal", .54, .64, [(0, .03), (.4, .105), (1, .03)], .7, 7, True),
                     tail_fin(n, b, .235, .130, 0.0, 13, .26), side_fins(n, b, .28, .55, .12, .042), belly_fins(n, b, .42, .06, .03))


ALL = [redbreast, bluegill, redear, warmouth, bass, crappie, perch, channel_cat, snail_bullhead, carp, golden_shiner, bluehead_chub, yellowfin_shiner, jumprock, mosquitofish, bartholomew, professor]


def finish(models):
    img = sheet.reshape(CH * ROWS, S, CW * COLS, S, 4).mean((1, 3))
    img[-24:, -24:, :3] = 1.0
    os.makedirs(ART, exist_ok=True)
    Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(ART, "fish_paint.png"), optimize=True)
    n = write_glb(os.path.join(ART, "fish.glb"), models)
    print(len(models), "models,", n, "triangles,", os.path.getsize(os.path.join(ART, "fish_paint.png")) // 1024, "KB paint,", os.path.getsize(os.path.join(ART, "fish.glb")) // 1024, "KB")


if __name__ == "__main__":
    for f in ALL: f()
    try:
        import build_finds
        build_finds.add(sys.modules[__name__])
    except ImportError: pass
    finish(MODELS)
