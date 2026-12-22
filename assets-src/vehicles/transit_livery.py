"""Draw original transit livery and PBR atlases with the game's bundled typefaces."""

from io import BytesIO
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFont
from transit_mesh import atomic

ROOT = Path(__file__).resolve().parents[2]
SANS = ROOT / "game/ui/fonts/sourcesans3/SourceSans3.ttf"
SERIF = ROOT / "game/ui/fonts/fraunces/Fraunces.ttf"
SCALE = 3
PALETTE = {
    # Albedo, roughness, metallic, emission. Warm metals retain colour on Mobile.
    "ink": ("182131", 0.58, 0),
    "tread": ("292835", 0.84, 0),
    "tire": ("363440", 0.78, 0),
    "carbon": ("4b4951", 0.65, 0.05),
    "liner": ("191923", 0.9, 0),
    "seal": ("202b35", 0.64, 0),
    "steel": ("87898b", 0.43, 0.31),
    "alloy": ("d1cdc2", 0.32, 0.43),
    "rim": ("f2e8cf", 0.29, 0.30),
    "brass": ("ebae50", 0.32, 0.36),
    "bronze": ("965632", 0.42, 0.28),
    "gold": ("ffdb87", 0.38, 0.21),
    "paper": ("fff4d9", 0.45, 0),
    "ivory": ("f5edda", 0.37, 0.03),
    "chalk": ("e2dfcc", 0.46, 0.02),
    "oak": ("bb6742", 0.53, 0, "4f2912"),
    "cherry": ("763d32", 0.47, 0),
    "honey": ("e39b5b", 0.48, 0, "613718"),
    "vinyl": ("306078", 0.65, 0, "291b0e"),
    "piping": ("70acb5", 0.55, 0, "422c15"),
    "priority": ("376eb2", 0.58, 0),
    "quilt": ("8f2c39", 0.7, 0, "331307"),
    "sand": ("d2bc94", 0.6, 0),
    "floor": ("55515a", 0.84, 0),
    "green": ("197652", 0.40, 0.02),
    "pine": ("114c45", 0.45, 0.03),
    "lime": ("9dc845", 0.42, 0),
    "lagoon": ("2499af", 0.40, 0),
    "cream": ("fff0bf", 0.4, 0, "46270e"),
    "red": ("c73530", 0.36, 0.04),
    "oxblood": ("81202b", 0.43, 0.03),
    "navy": ("202e50", 0.4, 0.03),
    "blue": ("37486a", 0.37, 0.07),
    "canopy": ("a92b30", 0.42, 0.02),
    "mirror": ("97bbca", 0.19, 0.45),
    "lit": ("fff5cb", 0.20, 0, "ffe5ae"),
    "amber": ("ffab37", 0.23, 0, "ff9226"),
    "tail": ("e63235", 0.23, 0, "ff3120"),
    "bulb": ("ffdf9d", 0.29, 0, "ffd18c"),
    "milk": ("ffe6ad", 0.42, 0, "bd8042"),
    "clere": ("e99840", 0.25, 0, "c56828"),
    "pearl": ("ece9da", 0.35, 0.10),
    "mat": ("3a4145", 0.82, 0),
}


def rgb(hexcode):
    return ImageColor.getrgb("#" + hexcode)


def mask(text, box, font=SANS, weight="Bold"):
    f = ImageFont.truetype(str(font), 180)
    f.set_variation_by_name(weight)
    im = Image.new("L", (int(f.getlength(text)) + 40, 360))
    ImageDraw.Draw(im).text((18, 160), text, font=f, anchor="lm", fill=255)
    return im.crop(im.getbbox()).resize(
        ((box[2] - box[0]) * SCALE, (box[3] - box[1]) * SCALE), Image.Resampling.LANCZOS
    )


class Atlas:
    def __init__(self, trolley):
        self.stem = "trolley_coach" if trolley else "greenlink_bus"
        self.regions = {}
        self.maps = [Image.new("RGB", (1024 * SCALE,) * 2, c) for c in ((38, 40, 50), (255, 125, 0), (0, 0, 0))]
        self.albedo, self.orm, self.emission = self.maps
        self.pen = ImageDraw.Draw(self.albedo)
        for i, (tag, (paint, rough, metal, *e)) in enumerate(PALETTE.items()):
            x, y = 64 * (i % 16), 64 * (i // 16)
            self.tile(tag, (x + 16, y + 16, x + 48, y + 48), paint, rough, metal, e[0] if e else "000000", 16)
        self.tile("board", (16, 208, 640, 294), "161d25", 0.41)
        self.tile("side", (16, 336, 1008, 488), "202e50" if trolley else "f5edda", 0.40)
        self.tile("logo", (16, 528, 516, 662), "202e50" if trolley else "f5edda", 0.40)
        self.tile("badge", (554, 528, 740, 714), "202e50", 0.39)
        self.tile("access", (780, 528, 970, 718), "235fa4", 0.39)
        self.tile("glass", (16, 744, 400, 1008), "496978", 0.24)
        self.tile("sideglass", (440, 744, 824, 1008), "334e60", 0.26)
        self.tile("small", (680, 208, 1008, 294), "202e50" if trolley else "114c45", 0.39)
        self.tile("grille", (864, 762, 1008, 1008), "182131", 0.54)
        for y in range(770, 1008, 18):
            self.poly([(864, y), (1008, y), (1008, y + 4), (864, y + 4)], "465057")
        self.windows(16, False)
        self.windows(440, True)
        self.access()
        if trolley:
            self.trolley()
        else:
            self.bus()

    def tile(self, tag, box, c, r, m=0, e="000000", pad=12):
        self.regions[tag] = box
        x, y, a, b = box
        area = tuple(p * SCALE for p in (x - pad, y - pad, a + pad, b + pad))
        for im, color in zip(self.maps, (rgb(c), (255, round(255 * r), round(255 * m)), rgb(e))):
            im.paste(color, area)

    def uv(self, tag, u, v):
        x, y, a, b = self.regions[tag]
        return ((x + u * (a - x)) / 1024, (b - v * (b - y)) / 1024)

    def text(self, s, box, c, font=SANS, e=None, weight="Bold"):
        stencil = mask(s, box, font, weight)
        dst = tuple(p * SCALE for p in box)
        self.albedo.paste(rgb(c), dst, stencil)
        if e:
            self.emission.paste(rgb(e), dst, stencil)

    def poly(self, pts, c):
        self.pen.polygon([(x * SCALE, y * SCALE) for x, y in pts], rgb(c))

    def line(self, pts, w, c):
        self.pen.line([(x * SCALE, y * SCALE) for x, y in pts], rgb(c), round(w * SCALE), joint="curve")

    def oval(self, box, c, width=None):
        box = tuple(i * SCALE for i in box)
        if width:
            self.pen.ellipse(box, outline=rgb(c), width=round(width * SCALE))
        else:
            self.pen.ellipse(box, fill=rgb(c))

    def windows(self, x, side):
        # Soft painted sky reflection with warm top spill from the cabin lamps.
        for j in range(264 * SCALE):
            t = j / (264 * SCALE)
            k = 0.52 + 0.39 * cos((t - 0.25) * pi * 1.5) - 0.11 * cos(3 * pi * t)
            col = tuple(
                int(a + k * (b - a)) for a, b in zip((22, 36, 51), (77, 125, 150) if side else (97, 150, 176))
            )
            for target, color in [
                (self.albedo, col),
                (self.emission, tuple(round((0.16 + 0.84 * (1 - t) ** 2) * v) for v in (119, 83, 49))),
            ]:
                target.paste(color, (x * SCALE, 744 * SCALE + j, (x + 384) * SCALE, 744 * SCALE + j + 1))
        overlay = ImageDraw.Draw(self.albedo, "RGBA")
        for p, w in [(x + 79, 28), (x + 117, 9), (x + 285, 53)]:
            overlay.polygon(
                [
                    (p * SCALE, 744 * SCALE),
                    ((p + w) * SCALE, 744 * SCALE),
                    ((p + w + 74) * SCALE, 1008 * SCALE),
                    ((p + 74) * SCALE, 1008 * SCALE),
                ],
                (255, 247, 220, 21),
            )

    def access(self):
        self.oval((854, 544, 886, 576), "ffffff")
        self.pen.arc(tuple(x * SCALE for x in (802, 589, 913, 700)), 12, 269, fill="white", width=11 * SCALE)
        self.line([(869, 571), (875, 632), (915, 632), (937, 680), (954, 673)], 12, "ffffff")
        self.line([(869, 602), (907, 602)], 11, "ffffff")

    def trolley(self):
        self.text("MAIN STREET", (37, 218, 619, 284), "ffda80", SERIF, "ffb34a")
        self.text("DOWNTOWN", (690, 225, 998, 277), "ffde8a", SERIF)
        self.text("TROLLEY", (37, 556, 495, 635), "ffe19c", SERIF)
        for i, w in ((4, 4), (13, 1.5)):
            self.pen.rounded_rectangle(
                tuple(t * SCALE for t in (16 + i, 336 + i, 1008 - i, 488 - i)),
                24 * SCALE,
                outline="#e5b363",
                width=round(w * SCALE),
            )
        self.text("GREENVILLE", (131, 374, 897, 466), "101829", SERIF)
        self.text("GREENVILLE", (127, 369, 893, 461), "ffdb81", SERIF)
        for x in (69, 954):
            self.poly(
                [
                    (x, 387),
                    (x + 7, 406),
                    (x + 30, 413),
                    (x + 7, 420),
                    (x, 439),
                    (x - 7, 420),
                    (x - 30, 413),
                    (x - 7, 406),
                ],
                "f3bf63",
            )
        for r, w in [(88, 5), (78, 2)]:
            self.oval((647 - r, 621 - r, 647 + r, 621 + r), "f9d687", w)
        self.text("7", (610, 569, 681, 673), "ffe19c", SERIF)

    def bus(self):
        self.text("GREENLINK", (33, 216, 623, 286), "ffc057", SANS, "ff9e2c", "Black")
        self.text("GREENVILLE", (692, 226, 996, 276), "fff4d9")
        # A ribbon following the Reedy, rising over the rear wheels on both sides.
        for color, height, amp, front in [
            ("a7cb50", 398, 60, 405),
            ("f5edda", 409, 62, 408),
            ("279cae", 413, 61, 410),
            ("197652", 423, 62, 414),
            ("114c45", 453, 52, 447),
        ]:
            pts = []
            for i in range(-12, 1005):
                u = min(1, max(0, i / 992))
                wave = height - amp * cos(pi * u**0.635) - 5 * sin(3 * pi * u) + 5
                t = max(0, (u - 0.869) / 0.131)
                pts.append((16 + i, wave + (front - wave) * t * t * (3 - 2 * t)))
            self.poly(pts + [(1020, 502), (4, 502)], color)
        self.text("green", (138, 569, 350, 643), "196c4b", SANS, None, "Black")
        self.text("link", (356, 550, 505, 624), "206681")
        self.leaf(20, 543, 0.60, "197652", "9dc845")
        self.oval((557, 531, 737, 711), "f5edda")
        self.leaf(579, 554, 0.73, "197652", "9dc845")

    def leaf(self, x, y, s, ink, light):
        for start, end, d, c in [((9, 155), (117, 6), 47, ink), ((67, 164), (184, 48), 37, light)]:
            path = []
            for sign in (1, -1):
                for j in range(41):
                    t = j / 40 if sign > 0 else 1 - j / 40
                    a, b = [k * (1 - t) + l * t + sign * d * sin(pi * t) for k, l in zip(start, end)]
                    path.append((x + a * s, y + b * s))
            self.poly(path, c)

    def save(self, folder):
        maps = {
            k: im.resize((1024, 1024), Image.Resampling.LANCZOS)
            for k, im in zip(("albedo", "orm", "emissive"), self.maps)
        }
        # A small stamped relief at the radiator slats. Keep gloss, glass and type smooth.
        normal = np.zeros((256, 256, 3), dtype=np.uint8)
        normal[:] = [128, 128, 255]
        for j in range(192, 250):
            a = 0.24 * sin((4 * j - 770) * pi / 9)
            normal[j, 216:252] = (128, round(127.5 * (1 + sin(a))), round(127.5 * (1 + cos(a))))
        maps["normal"] = Image.fromarray(normal)
        for suffix, im in maps.items():
            data = BytesIO()
            im.save(data, format="PNG")
            atomic(folder / f"{self.stem}_{suffix}.png", data.getvalue())
