#!/usr/bin/env python3
"""The three blocks she inks and prints by hand (game/content/handwork/print_table.gd), drawn as linocuts.

    python3 tools/build_handwork_prints.py            writes game/content/handwork/art/print_*.png

Each picture holds two plates: red = the part that takes the first ink, green = the part that takes the second.
Whatever belongs to neither is cut away and stays paper. They are drawn the way the print reads; the block shows
them mirrored, as real blocks are. Four times as large while drawing, then scaled down, so that every cut has a soft edge."""
import math, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np

W, H, K = 512, 640, 4
OUT = Path(__file__).resolve().parents[1] / "game/content/handwork/art"
FONT = Path(__file__).resolve().parents[1] / "game/ui/fonts/fraunces/Fraunces.ttf"


class Plates:
    def __init__(self, seed):
        self.p = [Image.new("L", (W * K, H * K), 0) for _ in range(2)]
        self.d = [ImageDraw.Draw(i) for i in self.p]
        self.r = random.Random(seed)

    def both(self, f):
        for d in self.d: f(d)

    def poly(self, plate, pts, on=True, cut=5.0):
        """A shape on one plate; everything of the other plate gives way to it, with a cut of `cut` between them."""
        q = [(x * K, y * K) for x, y in pts]
        if on:
            for d in self.d:
                d.polygon(q, fill=0)
                d.line(q + [q[0], q[1]], fill=0, width=int(cut * 2 * K), joint="curve")
            self.d[plate].polygon(q, fill=255)
        else:
            self.both(lambda d: d.polygon(q, fill=0))

    def line(self, pts, width, plate=None):
        """A cut (plate None) or a raised line."""
        q = [(x * K, y * K) for x, y in pts]
        for i, d in enumerate(self.d):
            fill = 255 if plate == i else 0
            d.line(q, fill=fill, width=int(width * K), joint="curve")
            for x, y in (q[0], q[-1]):
                w = width * K / 2
                d.ellipse((x - w, y - w, x + w, y + w), fill=fill)

    def score(self, pts, width):
        """A thin cut that only the first plate has."""
        self.d[0].line([(x * K, y * K) for x, y in pts], fill=0, width=int(width * K))

    def disc(self, plate, x, y, r, cut=5.0):
        self.poly(plate, [(x + math.cos(a / 40 * math.tau) * r, y + math.sin(a / 40 * math.tau) * r) for a in range(40)], cut=cut)

    def hole(self, x, y, r):
        self.both(lambda d: d.ellipse(((x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K), fill=0))

    def gouge(self, x, y, length, angle, wide=2.4):
        """One stroke of the tool: thin, thicker, thin."""
        a = math.radians(angle)
        dx, dy = math.cos(a) * length / 2, math.sin(a) * length / 2
        n = (-math.sin(a) * wide, math.cos(a) * wide)
        q = [(x - dx, y - dy), (x + n[0] / 2, y + n[1] / 2), (x + dx, y + dy), (x - n[0] / 2, y - n[1] / 2)]
        self.both(lambda d: d.polygon([(u * K, v * K) for u, v in q], fill=0))

    def words(self, text, y, size, spread=2.0):
        f = ImageFont.truetype(str(FONT), int(size * K))
        try: f.set_variation_by_axes([144, 800, 0, 0][:len(f.get_variation_axes())])
        except Exception: pass
        wide = sum(f.getlength(c) + spread * K for c in text) - spread * K
        x = (W * K - wide) / 2
        for c in text:
            for d in self.d: d.text((x, y * K), c, font=f, fill=0, anchor="lm", stroke_width=int(.5 * K))
            x += f.getlength(c) + spread * K

    def save(self, name):
        frame = Image.new("L", (W * K, H * K), 0)
        ImageDraw.Draw(frame).rounded_rectangle((10 * K, 10 * K, (W - 10) * K, (H - 10) * K), 10 * K, fill=255)
        out = []
        noise = np.asarray(Image.effect_noise((W // 3, H // 3), 70).resize((W, H), Image.BICUBIC), dtype=np.float32)
        for p in self.p:
            a = np.minimum(np.asarray(p), np.asarray(frame))
            small = np.asarray(Image.fromarray(a).resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(.9)), dtype=np.float32)
            out.append(np.clip((small + (noise - 128) * .22 - 128) * 3.2 + 128, 0, 255).astype(np.uint8))      # the edge a knife leaves
        out.append(np.zeros_like(out[0]))
        Image.fromarray(np.dstack(out)).save(OUT / name, optimize=True)
        print(name, [int(o.mean()) for o in out[:2]])


def rect(x0, y0, x1, y1): return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def arch(x, top, w, bottom, n=16):
    return [(x - w / 2, bottom), (x - w / 2, top + w / 2)] + [(x - math.cos(math.pi * i / n) * w / 2, top + w / 2 - math.sin(math.pi * i / n) * w / 2) for i in range(1, n)] + [(x + w / 2, top + w / 2), (x + w / 2, bottom)]


def sky(b, y0, y1, cx, cy, rays=26, inner=70):
    b.poly(1, rect(0, y0, W, y1))
    for i in range(rays):
        a = math.tau * (i + .5) / rays
        for k in range(3):
            r = inner + 34 + k * 74 + (i % 2) * 26
            b.gouge(cx + math.cos(a) * r, cy + math.sin(a) * r, 44 + 12 * k, math.degrees(a), 4.6)


def water(b, y0, y1, plate=1, seed=0):
    b.poly(plate, rect(0, y0, W, y1))
    r = random.Random(seed)
    y = y0 + 13
    row = 0
    while y < y1 - 6:
        x = -20 + (row % 2) * 38
        while x < W:
            l = r.uniform(46, 84)
            b.line([(x + i * l / 8, y + math.sin(i / 8 * math.pi) * -4.5) for i in range(9)], 3.6)
            x += l + r.uniform(14, 30)
        y += 17
        row += 1


def west_end():
    b = Plates(3)
    sky(b, 0, 474, 384, 98, 24, 52)
    # a long brick building with arched windows, a stepped gable, a chimney
    b.poly(0, [(40, 470), (40, 196), (96, 196), (96, 150), (150, 150), (150, 112), (232, 112), (232, 150), (286, 150), (286, 196), (472, 196), (472, 470)], cut=7)
    b.poly(0, rect(424, 142, 456, 196), cut=5)
    row = 0
    y = 126
    while y < 466:      # only the brick is scored, not the sky behind it
        b.score([(36, y), (476, y)], 2.3)
        x = 44 + (row % 2) * 17
        while x < 474:
            b.score([(x, y), (x, y + 15)], 2.3)
            x += 34
        y += 15
        row += 1
    b.disc(0, 384, 98, 40, 7)
    for i, (x, top, w, bottom) in enumerate([(191, 178, 58, 268), (92, 236, 52, 322), (191, 292, 64, 388), (290, 236, 52, 322), (372, 236, 52, 322), (440, 236, 40, 322), (92, 350, 52, 424), (290, 350, 52, 424), (372, 350, 52, 424), (440, 350, 40, 424)]):
        b.poly(1, arch(x, top, w, bottom), cut=7)
        b.line([(x, top - 2), (x, bottom)], 4.2)
        b.line([(x - w / 2, (top + bottom) / 2 + 8), (x + w / 2, (top + bottom) / 2 + 8)], 4.2)
    b.poly(1, arch(191, 398, 56, 470), cut=7)
    b.hole(207, 440, 4)
    # the riverwalk arches and the river
    b.poly(0, rect(0, 470, W, 530), cut=6)
    for x in range(52, 512, 102): b.poly(1, arch(x, 484, 66, 534), cut=6)
    water(b, 528, 640 - 84, 1, 4)
    b.poly(0, rect(0, 556, W, 640), cut=6)
    b.words("WEST END", 594, 62, 6)
    b.save("print_west_end.png")


def bell_tower():
    b = Plates(5)
    sky(b, 0, 420, 256, 150, 30, 66)
    for r in (86, 112, 138):      # three notes going out
        for s in (-1, 1):
            b.line([(256 + s * math.cos(a) * r, 176 - math.sin(a) * r) for a in [(-26 + 52 * i / 14) * math.pi / 180 for i in range(15)]], 9)
    # trees on both banks
    for x, y, r in [(40, 398, 46), (98, 408, 36), (150, 416, 28), (474, 396, 48), (414, 408, 36), (364, 417, 27)]:
        b.disc(0, x, y, r, 6)
        for k in range(7):
            a = math.tau * k / 7 + x
            b.gouge(x + math.cos(a) * r * .55, y + math.sin(a) * r * .55, r * .5, math.degrees(a) + 90, 4.5)
    # the tower: shaft, belfry with its open arches, cap and finial
    b.poly(0, [(212, 446), (218, 236), (294, 236), (300, 446)], cut=8)
    b.poly(0, rect(204, 214, 308, 238), cut=6)
    b.poly(0, rect(214, 130, 298, 216), cut=8)
    b.poly(0, rect(206, 116, 306, 132), cut=6)
    b.poly(0, [(212, 116), (256, 40), (300, 116)], cut=8)
    b.line([(256, 14), (256, 44)], 6, 0)
    b.disc(0, 256, 16, 7, 4)
    b.poly(1, arch(256, 142, 48, 212), cut=5)
    b.poly(0, [(240, 194), (246, 168), (256, 158), (266, 168), (272, 194)], cut=5)      # the bell
    b.disc(0, 256, 198, 5, 2)
    for y in range(250, 440, 13):
        b.line([(208, y), (304, y)], 2.2)
        for x in range(214 + (y // 13 % 2) * 11, 304, 22): b.line([(x, y), (x, y + 13)], 2.2)
    for y in (268, 330): b.poly(1, arch(256, y, 20, y + 42), cut=5)
    for y in range(52, 114, 12): b.line([(256 - (y - 38) * .56, y), (256 + (y - 38) * .56, y)], 2.4)
    b.poly(0, rect(0, 434, W, 452), cut=6)
    water(b, 456, 556, 1, 9)
    for i, y in enumerate(range(466, 552, 17)):      # its reflection
        w = 40 - i * 4
        b.line([(256 - w, y + 5), (256 + w, y + 5)], 7.5, 0)
    b.poly(0, rect(0, 556, W, 640), cut=6)
    b.words("BELL TOWER", 594, 54, 5)
    b.save("print_bell_tower.png")


def relay():
    b = Plates(8)
    b.poly(1, rect(0, 0, W, H))
    cx, cy = 256, 276
    for i in range(36):
        a = math.tau * i / 36
        for r, l in ((262, 60), (330, 66)): b.gouge(cx + math.cos(a + (r > 300) * .087) * r, cy + math.sin(a + (r > 300) * .087) * r, l, math.degrees(a), 5.5)
    b.disc(0, cx, cy, 206, 8)
    b.hole(cx, cy, 176)
    b.disc(1, cx, cy, 170, 6)
    for i in range(24):      # spokes, crossing the way real ones do
        a = math.tau * i / 24
        s = 1 if i % 2 else -1
        b.line([(cx + math.cos(a + s * .62) * 40, cy + math.sin(a + s * .62) * 40), (cx + math.cos(a) * 172, cy + math.sin(a) * 172)], 4.6)
    for i in range(30):
        a = math.tau * i / 30
        b.gouge(cx + math.cos(a) * 192, cy + math.sin(a) * 192, 20, math.degrees(a), 5)
    # a swamp rabbit's head in the hub
    b.disc(0, cx, cy, 86, 8)
    b.hole(cx, cy, 78)
    b.disc(1, cx, cy, 73, 4)
    for s in (-1, 1):
        b.poly(0, [(cx + s * (16 + 13 * math.cos(t) + 9 * math.sin(t) * .5), cy - 34 - 34 * math.sin(t)) for t in [math.tau * i / 26 for i in range(26)]], cut=4)
        b.line([(cx + s * 17, cy - 18), (cx + s * 21, cy - 54)], 6)
    b.poly(0, [(cx + math.cos(t) * 37, cy + 20 + math.sin(t) * 32) for t in [math.tau * i / 32 for i in range(32)]], cut=5)
    for s in (-1, 1):
        b.hole(cx + s * 15, cy + 12, 4.8)
        for k in (-1, 0, 1): b.line([(cx + s * 12, cy + 31 + k * 2), (cx + s * 31, cy + 30 + k * 7)], 2.2)
    b.poly(1, [(cx - 6, cy + 23), (cx + 6, cy + 23), (cx, cy + 30)], cut=3)
    # the three stops of the relay
    for k in range(3):
        a = math.radians(-90 + 120 * k)
        x, y = cx + math.cos(a) * 191, cy + math.sin(a) * 191
        b.disc(1, x, y, 42, 8)
        b.hole(x, y, 33)
        b.disc(0, x, y, 28, 3)
        if k == 0: b.poly(1, [(x - 14, y + 13), (x - 14, y - 2), (x, y - 15), (x + 14, y - 2), (x + 14, y + 13)], cut=3)      # a house
        elif k == 1:      # a cup
            b.poly(1, [(x - 12, y - 10), (x + 9, y - 10), (x + 6, y + 13), (x - 9, y + 13)], cut=3)
            b.line([(x + 9, y - 5), (x + 16, y - 2), (x + 13, y + 6), (x + 8, y + 7)], 3.6, 1)
        else:      # a heart
            b.poly(1, [(x + 13 * math.sin(t) ** 3, y - 1 - (10.5 * math.cos(t) - 4.2 * math.cos(2 * t) - 1.7 * math.cos(3 * t))) for t in [math.tau * i / 30 for i in range(30)]], cut=3)
    b.poly(0, rect(0, 540, W, 640), cut=7)
    b.words("GOOD NEIGHBOR", 586, 45, 4)
    b.save("print_relay.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    np.random.seed(29611)
    west_end(); bell_tower(); relay()
