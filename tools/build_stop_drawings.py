#!/usr/bin/env python3
"""What she draws at the stops of the World Missions (game/content/stops/): nine pages of a sketchbook and two chalk pictures.

    python3 tools/build_stop_drawings.py [name ...]     writes game/content/stops/art/{wet,gar,we}_*.png and chalk_*.png

A page is 512 x 402 and the file holds it twice: above with its watercolors, below with the pencil lines alone
(drawing.gdshader lets the one follow the other). Drawn three times as large, with a hand that is never quite steady."""
import math, random, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import numpy as np

W, H, K = 512, 402, 3
OUT = Path(__file__).resolve().parents[1] / "game/content/stops/art"
PAPER = (251, 243, 222)
INK = (72, 52, 58)


class Page:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.color = Image.new("RGB", (W * K, H * K), PAPER)
        self.lines = Image.new("L", (W * K, H * K), 0)
        self.d = ImageDraw.Draw(self.lines)
        n = np.random.default_rng(seed)
        g = Image.fromarray((n.random((26, 34)) * 255).astype("uint8")).resize((W * K, H * K), Image.BICUBIC)
        f = Image.fromarray((n.random((160, 200)) * 255).astype("uint8")).resize((W * K, H * K), Image.BICUBIC)
        self.pool = (np.asarray(g) / 255. - .5) * .8 + (np.asarray(f) / 255. - .5) * .35

    def smooth(self, pts, close=False, n=9):
        """a soft curve through the points"""
        p = [np.array(q, float) for q in pts]
        if len(p) < 3: return [tuple(p[0] + (p[1] - p[0]) * t / n) for t in range(n + 1)]
        q = [p[-1]] + p + [p[0], p[1]] if close else [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
        out = []
        for i in range(1, len(q) - 2):
            for k in range(n):
                t = k / n
                a, b, c, e = q[i - 1], q[i], q[i + 1], q[i + 2]
                out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3)))
        out.append(tuple(q[-2]))
        return out

    def line(self, pts, w=2.4, soft=True, close=False, dark=1.0, wob=.9):
        if close and not soft: pts = list(pts) + [pts[0]]
        p = self.smooth(pts, close) if soft else [q for a, b in zip(pts, pts[1:]) for q in self.smooth([a, b])]
        a, b = self.r.random() * 9, self.r.random() * 9
        q, s = [], 0
        for i, (x, y) in enumerate(p):
            s += 0 if i == 0 else math.dist(p[i], p[i - 1])
            q.append(((x + math.sin(s * .07 + a) * wob) * K, (y + math.sin(s * .055 + b) * wob) * K))
        for i in range(len(q) - 1):
            ww = w * K * (.72 + .28 * math.sin(i * .5 + a)) * (.5 if i in (0, len(q) - 2) else 1)
            self.d.line((q[i], q[i + 1]), fill=int(255 * dark), width=max(1, int(ww)))
            r = ww / 2
            self.d.ellipse((q[i][0] - r, q[i][1] - r, q[i][0] + r, q[i][1] + r), fill=int(255 * dark))

    def wash(self, pts, col, soft=True, strong=.86, edge=.22, spill=3.0):
        """a pool of color: uneven inside, darker at its rim, and never quite where the pencil went"""
        p = self.smooth(pts, True) if soft else pts
        dx, dy = self.r.uniform(-spill, spill), self.r.uniform(-spill, spill)
        m = Image.new("L", (W * K, H * K), 0)
        ImageDraw.Draw(m).polygon([((x + dx) * K, (y + dy) * K) for x, y in p], fill=255)
        m = m.filter(ImageFilter.GaussianBlur(1.6 * K))
        a = np.asarray(m) / 255.
        rim = np.clip(a - np.asarray(m.filter(ImageFilter.GaussianBlur(5 * K))) / 255., 0, 1)
        full = np.clip((a - .35) * 3.2, 0, 1) * np.clip(strong + self.pool * .42 + rim * edge * 3, 0, 1)
        c = np.asarray(self.color, float)
        t = np.array([int(col[i:i + 2], 16) for i in (1, 3, 5)], float)
        mixed = c * (1 - full[..., None]) + (t * .80 + c * t / 255. * .20) * full[..., None]
        self.color = Image.fromarray(np.clip(mixed, 0, 255).astype("uint8"))

    def dots(self, pts, r, col):
        for x, y in pts: self.wash([(x + math.cos(a) * r, y + math.sin(a) * r) for a in np.arange(0, 6.28, .9)], col, spill=.6)

    def save(self, name):
        ink = Image.new("RGB", self.color.size, INK)
        grain = np.clip(.80 + self.pool * .5, 0, 1)
        m = Image.fromarray((np.asarray(self.lines.filter(ImageFilter.GaussianBlur(.5 * K))) * grain).astype("uint8"))
        page = Image.new("RGB", self.color.size, PAPER)
        out = Image.new("RGB", (W, H * 2))
        out.paste(Image.composite(ink, self.color, m).resize((W, H), Image.LANCZOS), (0, 0))
        out.paste(Image.composite(ink, page, m).resize((W, H), Image.LANCZOS), (0, H))
        OUT.mkdir(parents=True, exist_ok=True)
        out.save(OUT / f"{name}.png", optimize=True)


# ---- things that come back --------------------------------------------------------------------------------------------------
FALL = ["#e58a3a", "#d9652f", "#eeb04a"]
SKY, GRASS, LEAF, RIVER, TRUNK = "#bfdde0", "#b9c777", "#7f9f52", "#7db7c4", "#8a5f45"


def tree(p, x, y, s, col, trunk=True):
    if trunk:
        p.wash([(x - 5 * s, y), (x - 3 * s, y - 45 * s), (x + 3 * s, y - 45 * s), (x + 5 * s, y)], TRUNK, False, spill=1)
        p.line([(x - 4 * s, y), (x - 3 * s, y - 40 * s)], 2); p.line([(x + 5 * s, y), (x + 3 * s, y - 40 * s)], 2)
    c = [(x - 34 * s, y - 52 * s), (x - 30 * s, y - 80 * s), (x - 6 * s, y - 102 * s), (x + 24 * s, y - 88 * s), (x + 36 * s, y - 62 * s), (x + 12 * s, y - 42 * s), (x - 14 * s, y - 40 * s)]
    p.wash(c, col)
    p.line(c, 2.3, close=True, wob=2.2)
    for k in range(3): p.line([(x + (-16 + k * 14) * s, y - (62 + 8 * (k % 2)) * s), (x + (-9 + k * 14) * s, y - (57 + 8 * (k % 2)) * s), (x + (-2 + k * 14) * s, y - (63 + 8 * (k % 2)) * s)], 1.6)


def reeds(p, x, y, n, tall, seed=1):
    r = random.Random(seed)
    for i in range(n):
        bx = x + (i - n / 2) * 8 + r.uniform(-3, 3); h = tall * r.uniform(.72, 1.05); lean = r.uniform(-14, 14)
        p.wash([(bx - 3, y), (bx + lean * .5, y - h * .55), (bx + lean, y - h), (bx + 3, y)], LEAF, strong=.8, spill=1)
        p.line([(bx, y), (bx + lean * .3, y - h * .5), (bx + lean, y - h)], 2)
        if i % 3 == 1:
            tx, ty = bx + lean, y - h
            p.wash([(tx - 5, ty + 14), (tx - 5, ty - 12), (tx + 5, ty - 12), (tx + 5, ty + 14)], "#9a6238", spill=.6)
            p.line([(tx - 5, ty + 12), (tx - 5, ty - 10), (tx, ty - 16), (tx + 5, ty - 10), (tx + 5, ty + 12)], 2, close=True)


def sky(p, y=150): p.wash([(26, 26), (W - 30, 22), (W - 26, y - 12), (300, y + 8), (160, y - 10), (24, y)], SKY, strong=.62, edge=.1)


# ---- the river survey -------------------------------------------------------------------------------------------------------
def wet_river():
    p = Page(3); sky(p)
    p.wash([(20, 150), (170, 132), (340, 146), (W - 20, 130), (W - 20, 380), (20, 384)], GRASS, strong=.7)
    river = [(300, 150), (262, 178), (330, 214), (250, 262), (150, 320), (120, 384), (400, 384), (412, 310), (430, 236), (356, 186), (326, 150)]
    p.wash(river, RIVER)
    p.line([(300, 150), (262, 178), (326, 214), (250, 262), (150, 320), (118, 384)], 2.6)
    p.line([(326, 150), (356, 186), (430, 236), (412, 310), (400, 384)], 2.6)
    p.line([(20, 150), (170, 134), (300, 148)], 2); p.line([(330, 146), (W - 20, 132)], 2)
    for x, y in ((290, 300), (330, 256), (240, 352), (350, 340)): p.line([(x - 22, y), (x - 8, y - 4), (x + 8, y + 2), (x + 24, y - 2)], 1.8)
    for i, (x, s) in enumerate(((66, .8), (130, .6), (420, .75), (476, .9))): tree(p, x, 162, s, FALL[i % 3])
    reeds(p, 74, 372, 11, 130, 4)
    # a heron
    p.wash([(438, 290), (462, 268), (486, 282), (470, 304), (446, 304)], "#8ea3b4", spill=1)
    p.line([(438, 296), (462, 268), (488, 284), (466, 306), (438, 296)], 2.4)
    p.line([(462, 270), (452, 246), (462, 226), (456, 214)], 2.6); p.line([(456, 214), (430, 220)], 2.6); p.line([(458, 213), (472, 210)], 2)
    p.line([(460, 304), (458, 346)], 2); p.line([(470, 303), (472, 346)], 2)
    p.save("wet_river")


def wet_path():
    p = Page(8); sky(p, 160)
    p.wash([(20, 164), (260, 150), (W - 20, 160), (W - 20, 382), (20, 382)], GRASS, strong=.72)
    way = [(236, 156), (214, 200), (262, 250), (210, 310), (150, 384), (372, 384), (356, 312), (330, 250), (262, 200), (256, 156)]
    p.wash(way, "#e6d0a4", strong=.95)
    p.line([(236, 156), (214, 200), (262, 250), (210, 310), (150, 384)], 2.6); p.line([(256, 156), (262, 200), (330, 250), (356, 312), (372, 384)], 2.6)
    for i, (x, y, s) in enumerate(((96, 236, 1.35), (176, 176, .7), (330, 174, .65), (420, 226, 1.25))): tree(p, x, y, s, FALL[i % 3])
    # a bicycle on the path
    for x in (244, 306):
        p.line([(x + math.cos(a) * 20, 322 + math.sin(a) * 20) for a in np.arange(0, 6.28, .7)], 2.6, close=True)
    p.line([(244, 322), (262, 290), (296, 290), (276, 322), (244, 322)], 3, False); p.line([(262, 290), (276, 322)], 3, False)
    p.line([(306, 322), (292, 280), (302, 274)], 3, False); p.line([(252, 284), (270, 283)], 4, False)
    for i in range(9): p.line([(44 + i * 11, 372), (47 + i * 11, 352 - 5 * (i % 3))], 2)
    p.dots([(48, 346), (72, 340), (94, 350), (120, 344), (430, 330), (452, 342), (476, 326)], 5, "#e8858a")
    p.save("wet_path")


def wet_bridge():
    p = Page(12); sky(p, 170)
    for i, (x, s) in enumerate(((44, .85), (104, .7), (174, .55), (330, .55), (410, .75), (474, .9))): tree(p, x, 206, s, FALL[(i + 1) % 3])
    p.wash([(20, 206), (W - 20, 204), (W - 20, 270), (400, 262), (110, 262), (20, 272)], GRASS, strong=.72)
    p.wash([(20, 280), (150, 262), (380, 262), (W - 20, 282), (W - 20, 384), (20, 384)], RIVER)
    deck = lambda t, k=0: (34 + 444 * t, 236 - 34 * math.sin(math.pi * t) + k)
    p.wash([deck(i / 12) for i in range(13)] + [deck(1 - i / 12, 15) for i in range(13)], "#c9855a", False)
    for k in (0, 15): p.line([deck(i / 12, k) for i in range(13)], 2.8)
    p.line([deck(i / 12, -34) for i in range(13)], 2.6); p.line([deck(i / 12, -18) for i in range(13)], 1.7)
    for i in range(17): p.line([deck(i / 16, -36), deck(i / 16, 0)], 2, False)
    for t in (.2, .8): p.line([deck(t, 15), (deck(t)[0], 292)], 4.5, False); p.line([(deck(t)[0] + 13, deck(t, 16)[1]), (deck(t)[0] + 13, 292)], 2.4, False)
    p.line([(20, 280), (150, 264), (380, 264), (W - 20, 282)], 2.4)
    for x, y in ((90, 320), (210, 304), (300, 340), (420, 318), (160, 362), (380, 368)): p.line([(x - 26, y), (x - 9, y - 4), (x + 9, y + 2), (x + 26, y - 2)], 1.8)
    # two ducks
    for x, y, s in ((236, 326, 1), (288, 318, .8)):
        p.wash([(x - 16 * s, y), (x, y - 9 * s), (x + 16 * s, y - 3 * s), (x + 8 * s, y + 7 * s), (x - 10 * s, y + 7 * s)], "#f0dcae", spill=.5)
        p.line([(x - 18 * s, y - 4 * s), (x - 10 * s, y + 7 * s), (x + 9 * s, y + 7 * s), (x + 16 * s, y - 6 * s), (x + 12 * s, y - 16 * s), (x + 20 * s, y - 19 * s), (x + 27 * s, y - 13 * s), (x + 18 * s, y - 10 * s)], 2.2)
    p.save("wet_bridge")


# ---- the garden guide ----------------------------------------------------------------------------------------------------------
def flower(p, x, y, r, col, mid, n=8):
    for i in range(n):
        a = i * math.tau / n; b = .30
        q = [(x + math.cos(a - b) * r * .35, y + math.sin(a - b) * r * .35), (x + math.cos(a - b * .7) * r * .9, y + math.sin(a - b * .7) * r * .9), (x + math.cos(a) * r, y + math.sin(a) * r), (x + math.cos(a + b * .7) * r * .9, y + math.sin(a + b * .7) * r * .9), (x + math.cos(a + b) * r * .35, y + math.sin(a + b) * r * .35)]
        p.wash(q, col, spill=1); p.line(q, 1.9, close=True)
    m = [(x + math.cos(a) * r * .3, y + math.sin(a) * r * .3) for a in np.arange(0, 6.28, .8)]
    p.wash(m, mid, spill=.5); p.line(m, 2.2, close=True)


def butterfly(p, x, y, s, tilt=0., col="#e98a33"):
    c, t = math.cos(tilt), math.sin(tilt)
    at = lambda u, v: (x + (u * c - v * t) * s, y + (u * t + v * c) * s)
    for k in (-1, 1):
        up = [at(3 * k, -4), at(22 * k, -40), at(52 * k, -46), at(58 * k, -24), at(34 * k, -2), at(4 * k, 2)]
        lo = [at(4 * k, 2), at(34 * k, 4), at(44 * k, 22), at(28 * k, 40), at(12 * k, 26)]
        for q in (up, lo): p.wash(q, col, spill=1); p.line(q, 3.4, close=True)
        for q in ((26, -26), (42, -30)): p.line([at(5 * k, -3), at(q[0] * k, q[1] + 6)], 2)
        p.line([at(6 * k, 4), at(30 * k, 22)], 2)
        p.line([at(1 * k, -14), at(10 * k, -32), at(16 * k, -34)], 1.8)
    p.line([at(0, -16), at(0, 26)], 6, False)


def gar_milkweed():
    p = Page(21); p.wash([(40, 40), (470, 30), (480, 300), (30, 310)], "#e3ead0", strong=.6, edge=.05)
    for sx, top, seed in ((180, 96, 1), (330, 140, 2)):
        p.line([(sx + 16, 380), (sx + 6, 240), (sx, top)], 4)
        for i in range(5):
            y = 350 - i * 46
            for k in (-1, 1):
                q = [(sx + 8, y), (sx + 34 * k, y - 26), (sx + 78 * k, y - 40), (sx + 58 * k, y - 10), (sx + 8, y + 4)]
                p.wash(q, "#83a65a", spill=1.5); p.line(q, 2.2, close=True); p.line([(sx + 8, y), (sx + 72 * k, y - 37)], 1.5)
        for i in range(13):
            a = i * 2.4; r = 7 * math.sqrt(i)
            x, y = sx + math.cos(a) * r * 1.5, top + math.sin(a) * r * .9 - 8
            q = [(x + math.cos(b) * 9, y + math.sin(b) * 9) for b in np.arange(0, 6.28, 1.26)]
            p.wash(q, ("#e58a8f", "#dc6f7c", "#f0b0a8")[i % 3], spill=1); p.line(q, 1.8, close=True)
    butterfly(p, 410, 96, 1.05, .35)
    # a caterpillar on its leaf
    for i in range(7):
        x, y = 206 + i * 9, 262 - 6 * math.sin(i * .5)
        q = [(x + math.cos(b) * 7, y + math.sin(b) * 8) for b in np.arange(0, 6.28, 1.)]
        p.wash(q, ("#f1d24a", "#fbf3de")[i % 2], spill=.3); p.line(q, 2.2, close=True)
    p.save("gar_milkweed")


def gar_shade():
    p = Page(25); sky(p, 210)
    p.wash([(20, 270), (250, 250), (W - 20, 268), (W - 20, 384), (20, 384)], GRASS)
    p.wash([(90, 300), (250, 284), (420, 300), (400, 340), (240, 352), (110, 338)], "#7d9a5a", strong=.7)
    p.wash([(226, 310), (238, 200), (224, 150), (292, 150), (278, 204), (296, 312)], TRUNK)
    p.line([(214, 316), (238, 262), (236, 200), (212, 158)], 3); p.line([(306, 316), (280, 262), (282, 204), (312, 160)], 3)
    for y in (220, 246, 274): p.line([(250, y), (256, y + 12), (252, y + 22)], 1.7)
    crown = [(60, 140), (54, 84), (110, 40), (190, 28), (262, 22), (344, 30), (420, 52), (458, 104), (430, 156), (350, 176), (262, 164), (170, 180), (96, 172)]
    p.wash(crown, FALL[0]); p.wash([(110, 120), (130, 70), (230, 50), (300, 60), (260, 110), (170, 140)], FALL[2], strong=.6)
    p.line(crown, 2.8, close=True, wob=4)
    for x, y in ((120, 100), (180, 76), (250, 96), (320, 80), (380, 110), (220, 136), (310, 136), (150, 140)): p.line([(x - 14, y + 4), (x, y - 5), (x + 15, y + 5)], 1.9)
    p.line([(20, 272), (200, 258)], 2); p.line([(320, 256), (W - 20, 268)], 2)
    # a wren's house in the tree, a rabbit below
    p.wash([(350, 196), (350, 236), (386, 236), (386, 196), (368, 178)], "#6fa3b5", False, spill=1)
    p.line([(350, 236), (350, 196), (368, 178), (386, 196), (386, 236), (350, 236)], 2.5, False); p.line([(368, 178), (366, 158)], 2)
    p.line([(368 + math.cos(a) * 6, 210 + math.sin(a) * 6) for a in np.arange(0, 6.28, .8)], 3, close=True)
    rabbit(p, 140, 322, .62)
    p.save("gar_shade")


def rabbit(p, x, y, s, col="#a9805d", line=2.4):
    at = lambda q: [(x + u * s, y + v * s) for u, v in q]
    body = at([(-52, 26), (-60, -6), (-34, -36), (6, -40), (26, -52), (34, -70), (56, -72), (72, -54), (66, -36), (48, -26), (44, 4), (50, 28), (0, 32)])
    if col:
        p.wash(body, col, spill=1)
        for q in ([(36, -68), (22, -110), (34, -122), (50, -74)], [(48, -72), (48, -116), (62, -122), (62, -72)]): p.wash(at(q), col, spill=1)
        p.wash(at([(-64, 14), (-72, 4), (-62, -6), (-52, 4)]), "#fbf3de", spill=.5)
    p.line(body, line, close=True)
    for q in ([(36, -68), (22, -104), (32, -122), (46, -98), (48, -74)], [(48, -73), (46, -108), (60, -124), (66, -100), (60, -72)]): p.line(at(q), line)
    p.line(at([(-54, 14), (-70, 14), (-74, 0), (-60, -6)]), line); p.line(at([(-30, 28), (-36, 4), (-14, -8), (4, 8)]), line)
    p.line(at([(58, -56), (59, -54)]), line * 2, False); p.line(at([(72, -52), (70, -46)]), line)


def gar_water():
    p = Page(29); p.wash([(30, 40), (480, 34), (484, 250), (30, 260)], "#dfe9dc", strong=.6, edge=.05)
    p.wash([(20, 262), (W - 20, 256), (W - 20, 384), (20, 384)], GRASS)
    bowl = [(130, 268), (150, 330), (200, 352), (300, 352), (352, 330), (372, 268)]
    p.wash(bowl + [(250, 286)], "#b9a68f"); p.line(bowl, 3)
    rim = [(250 + math.cos(a) * 124, 266 + math.sin(a) * 26) for a in np.arange(0, 6.28, .4)]
    p.wash(rim, RIVER); p.line(rim, 2.8, close=True)
    p.line([(180, 268), (210, 262), (236, 268)], 1.8); p.line([(262, 276), (290, 270), (318, 276)], 1.8)
    for x, y, r in ((300, 262, 15), (324, 268, 10)):
        q = [(x + math.cos(a) * r, y + math.sin(a) * r * .7) for a in np.arange(0, 6.28, .8)]; p.wash(q, "#cfc0a6", spill=.5); p.line(q, 2, close=True)
    butterfly(p, 214, 214, .85, -.25); butterfly(p, 318, 118, .6, .4, "#e9c14a")
    for x, y, r, c in ((64, 210, 30, "#c178a8"), (102, 150, 26, "#d58ab4"), (440, 190, 32, "#c178a8")):
        p.line([(x, y), (x + 4, 372)], 3); flower(p, x, y, r, c, "#b5702e")
        q = [(x + 3, 320), (x + 28, 300), (x + 40, 304), (x + 20, 322)]; p.wash(q, LEAF, spill=1); p.line(q, 2, close=True)
    p.save("gar_water")


# ---- the rhythm of the West End ------------------------------------------------------------------------------------------------
def we_brick():
    p = Page(33); r = random.Random(4)
    p.wash([(26, 24), (486, 22), (488, 380), (24, 382)], "#d98f6b", False, strong=.6)
    for j in range(9):
        for i in range(-1, 7):
            x, y = 34 + i * 80 + (40 if j % 2 else 0), 32 + j * 39
            a, b = max(x, 28), min(x + 72, 484)
            if b - a < 14: continue
            arch = math.hypot((x + 36 - 256) / 118, (y + 16 - 392) / 250) < 1
            if arch: continue
            q = [(a, y), (b, y + r.uniform(-2, 2)), (b, y + 31), (a, y + 31)]
            p.wash(q, r.choice(["#b9573a", "#c96a45", "#a84c36", "#cf7d54"]), False, spill=2)
            p.line(q, 2.1, False, close=True)
    arch = lambda k: [(256 - k, 384)] + [(256 - math.cos(a) * k, 250 - math.sin(a) * k * 1.05) for a in np.linspace(0, math.pi, 13)] + [(256 + k, 384)]
    p.wash(arch(104), "#e9d2a6", False, strong=1, spill=0); p.wash(arch(74), "#5f7f86", False, strong=1, spill=0)
    for k in (104, 74): p.line(arch(k), 3, False)
    for a in np.linspace(0, math.pi, 12): p.line([(256 - math.cos(a) * 75, 250 - math.sin(a) * 78), (256 - math.cos(a) * 103, 250 - math.sin(a) * 108)], 2.2, False)
    p.line([(256, 174), (256, 384)], 2.4, False); p.line([(184, 270), (328, 270)], 2.4, False)
    p.save("we_brick")


def we_windows():
    p = Page(37); sky(p, 90)
    p.wash([(24, 66), (488, 62), (488, 384), (24, 384)], "#cf8a62", False, strong=.85)
    p.wash([(18, 48), (494, 44), (494, 74), (18, 78)], "#efdcb4", False, strong=.95); p.line([(18, 48), (494, 44), (494, 74), (18, 78)], 2.8, False, close=True)
    for i in range(24): p.line([(30 + i * 20, 62), (30 + i * 20, 74)], 2, False)
    for i in range(4):
        x = 78 + i * 118
        for k, c in ((40, "#efdcb4"), (28, "#54757e")):
            q = [(x - k, 222)] + [(x - math.cos(a) * k, 138 - math.sin(a) * k) for a in np.linspace(0, math.pi, 9)] + [(x + k, 222)]
            p.wash(q, c, False, strong=1, spill=1); p.line(q + [q[0]], 2.5, False)
        p.line([(x, 112), (x, 222)], 2, False); p.line([(x - 28, 168), (x + 28, 168)], 2, False)
        p.wash([(x - 44, 222), (x + 44, 222), (x + 44, 232), (x - 44, 232)], "#efdcb4", False, spill=.5); p.line([(x - 44, 227), (x + 44, 227)], 4, False)
    for i in range(2):      # two shops with awnings
        x = 34 + i * 226
        p.wash([(x + 12, 300), (x + 206, 300), (x + 206, 380), (x + 12, 380)], "#54757e", False, strong=1); p.line([(x + 12, 300), (x + 12, 382)], 3, False); p.line([(x + 206, 300), (x + 206, 382)], 3, False)
        for k in range(8):
            a = x + k * 27.2
            q = [(a + 6, 256), (a + 30, 256), (a + 27, 304), (a, 304)]
            p.wash(q, [("#4f8a78", "#fbf3de"), ("#c4573c", "#fbf3de")][i][k % 2], False, strong=1, spill=.6); p.line(q, 2, False, close=True)
        for k in (70, 140): p.line([(x + k, 306), (x + k, 380)], 2.2, False)
    p.save("we_windows")


def we_street():
    p = Page(41); sky(p, 200)
    p.wash([(20, 312), (W - 20, 306), (W - 20, 384), (20, 384)], "#e2cfa6", strong=.8)
    x = 26; r = random.Random(3)
    for i, (w, h, c) in enumerate(((78, 150, "#c4694a"), (62, 190, "#e2b278"), (88, 128, "#8fa58a"), (70, 170, "#b9573a"), (90, 140, "#e7cfa0"), (66, 182, "#c98564"))):
        y = 318 - h
        p.wash([(x, y), (x + w, y - 2), (x + w, 318), (x, 318)], c, False); p.line([(x, 318), (x, y), (x + w, y - 2), (x + w, 318)], 2.8, False)
        p.line([(x - 3, y - 7), (x + w + 3, y - 9)], 4.5, False)
        for a in range(2 + (w > 80)):
            for b in range(int((h - 62) // 40)):
                q = [(x + 12 + a * 27, y + 16 + b * 40), (x + 28 + a * 27, y + 16 + b * 40), (x + 28 + a * 27, y + 42 + b * 40), (x + 12 + a * 27, y + 42 + b * 40)]
                p.wash(q, "#54757e" if r.random() < .7 else "#f4c95c", False, strong=1, spill=.6); p.line(q, 1.9, False, close=True)
        p.wash([(x + 6, 272), (x + w - 6, 272), (x + w - 2, 288), (x + 2, 288)], ("#4f8a78", "#c4573c", "#f0b43e")[i % 3], False, strong=1, spill=.6); p.line([(x + 6, 272), (x + w - 6, 272), (x + w - 2, 288), (x + 2, 288)], 2, False, close=True)
        p.line([(x + w * .5 - 8, 318), (x + w * .5 - 8, 294), (x + w * .5 + 8, 294), (x + w * .5 + 8, 318)], 2, False)
        x += w
    p.line([(20, 318), (W - 20, 314)], 3)
    for i, (a, s) in enumerate(((92, .95), (262, .8), (424, 1.0))): tree(p, a, 356, s, FALL[i % 3])
    p.line([(20, 372), (240, 366), (W - 20, 372)], 2)
    p.save("we_street")


# ---- chalk on the trail ----------------------------------------------------------------------------------------------------------
def chalk(name, strokes):
    im = Image.new("RGBA", (512 * 2, 512 * 2), (255, 250, 235, 0))
    r = random.Random(name)
    for col, w, pts in strokes:
        rgb = tuple(int(col[i:i + 2], 16) for i in (1, 3, 5))
        layer = Image.new("L", im.size, 0); d = ImageDraw.Draw(layer)
        for _ in range(3):
            ox, oy = r.uniform(-3, 3), r.uniform(-3, 3)
            q = [(x * 2 + ox + r.uniform(-1.5, 1.5), y * 2 + oy + r.uniform(-1.5, 1.5)) for x, y in pts]
            d.line(q, fill=235, width=int(w * 2 * .8), joint="curve")
            for x, y in q: d.ellipse((x - w * .8, y - w * .8, x + w * .8, y + w * .8), fill=235)
        layer = layer.filter(ImageFilter.GaussianBlur(1.6))
        a = np.asarray(im, float); m = np.asarray(layer, float)[..., None] / 255
        a[..., :3] = a[..., :3] * (1 - m) + np.array(rgb) * m
        a[..., 3:] = np.maximum(a[..., 3:], m * 255)
        im = Image.fromarray(a.astype("uint8"), "RGBA")
    # no black under the clear parts: they would show as dark rims
    im.resize((512, 512), Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def ring(x, y, rx, ry, a=0., b=math.tau, n=30): return [(x + math.cos(a + (b - a) * i / n) * rx, y + math.sin(a + (b - a) * i / n) * ry) for i in range(n + 1)]


def chalk_rabbit():
    P, L, Y, B = "#fff6e4", "#f3a6b4", "#ffd76a", "#9ed3e6"
    s = [(P, 11, ring(236, 330, 116, 84)), (P, 11, ring(356, 226, 62, 56)), (P, 11, ring(338, 116, 21, 68)), (P, 11, ring(392, 120, 21, 66)),
         (L, 8, [(338, 80), (338, 150)]), (L, 8, [(392, 84), (392, 152)]), (P, 11, ring(108, 316, 30, 28)), (P, 9, ring(378, 216, 5, 6)), (L, 9, ring(416, 238, 6, 5)),
         (P, 11, [(300, 396), (330, 426), (374, 424)]), (P, 11, [(150, 392), (190, 426), (260, 424)])]
    for i in range(5): s.append((Y, 9, ring(70 + i * 88, 474, 12, 9)))
    for i, c in enumerate((B, L, Y)): s.append((c, 9, [(56, 150 + i * 40), (120, 138 + i * 40), (176, 152 + i * 40)]))
    chalk("chalk_rabbit", s)


def chalk_sun():
    P, L, Y, B, G = "#fff6e4", "#f3a6b4", "#ffd76a", "#9ed3e6", "#a9d59a"
    s = [(Y, 13, ring(256, 190, 74, 72))]
    for i in range(12):
        a = i * math.tau / 12
        s.append(((Y, L)[i % 2], 11, [(256 + math.cos(a) * 98, 190 + math.sin(a) * 96), (256 + math.cos(a) * 142, 190 + math.sin(a) * 138)]))
    s += [(P, 8, ring(232, 178, 5, 7)), (P, 8, ring(282, 178, 5, 7)), (P, 9, ring(256, 196, 32, 26, .35, math.pi - .35))]
    for k in range(2): s.append((B, 11, [(40 + i * 24, 402 + k * 42 + math.sin(i * 1.1) * 13) for i in range(19)]))
    for x in (74, 438):
        s += [(G, 9, [(x, 372), (x, 300)]), (L, 11, ring(x, 284, 19, 17))]
    chalk("chalk_sun", s)


ALL = [wet_river, wet_path, wet_bridge, gar_milkweed, gar_shade, gar_water, we_brick, we_windows, we_street, chalk_rabbit, chalk_sun]
if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]: f(); print(f.__name__)
