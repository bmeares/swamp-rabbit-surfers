"""Illustration, sign and material tiles for the Greenville Zoo entrance."""

import json
from math import sin
from pathlib import Path

import cv2
import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFont
from sunday_zoo_mesh import ZOO, png

FONT = Path("/usr/share/fonts/julietaula-montserrat-fonts/Montserrat-Bold.otf")
# Stock regions stay intact for the pavers, map, lamps and plaza furniture.
PALETTE = {
    "ink": "#233637",
    "orange": "#f47f29",
    "honey": "#ffb849",
    "cream": "#fbe6b6",
    "fern": "#347752",
    "leaflet": "#82ac47",
    "lime": "#bbcd53",
    "ivy": "#1f573c",
    "bud": "#fff9cc",
    "petal": "#ef6557",
    "gold": "#ffb432",
    "berry": "#bc4140",
    "cocoa": "#733f29",
    "sun": "#ffe362",
    "jade": "#14736b",
    "sky": "#439eac",
}
LABELS = [("greenville", -3.037, 1.005, "ink"), ("zoo", 1.12, 2.936, "orange")]
PAPER = "#fff2cd"


def atlas(src):
    regions = json.loads((src / f"{ZOO}_layout.json").read_text())["regions"]
    rects = {k: tuple(r["rect_px"]) for k, r in regions.items()}
    for i, k in enumerate(PALETTE):
        rects[k] = (1024 + 64 * (i % 4), 256 + 64 * (i // 4), 64, 64)
    uv = {}
    for k, (x, y, w, h) in rects.items():
        margin = 14 if k in PALETTE else 6
        uv[k] = np.array([x + margin, y + margin, w - 2 * margin, h - 2 * margin]) / 2048
    return rects, uv


def text_mask(label):
    font = ImageFont.truetype(str(FONT), 256)
    box = font.getbbox(label)
    im = Image.new("L", (box[2] - box[0] + 10, box[3] - box[1] + 10))
    ImageDraw.Draw(im).text((5 - box[0], 5 - box[1]), label, font=font, fill=255)
    return im.crop(im.getbbox())


def letters(word, tolerance=1.45):
    im = text_mask(word)
    contours, tree = cv2.findContours(np.asarray(im), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)

    def path(i):
        p = cv2.approxPolyDP(contours[i], tolerance, True)[:, 0, :]
        return p / (np.array(im.size) - 1)

    for i, rec in enumerate(tree[0]):
        if rec[3] == -1:
            holes = [path(j) for j, item in enumerate(tree[0]) if item[3] == i]
            yield shapely.orient_polygons(shapely.Polygon(path(i), holes))


def illustration(w, h):
    """Original mural, with layered hills, sun, acacias and a family on the skyline."""
    a = np.linspace(0, 1, h)[:, None, None]
    im = Image.fromarray(
        np.broadcast_to((1 - a) * [246, 143, 74] + a * [255, 226, 138], (h, w, 3)).astype("uint8")
    ).copy()
    d = ImageDraw.Draw(im)
    d.ellipse((0.57 * w, 0.15 * h, 0.73 * w, 0.65 * h), fill="#fff1a4")
    for k, col in enumerate(["#e39854", "#b9693b", "#48674d", "#294d42"]):
        d.polygon(
            [
                (0, h),
                *(
                    (
                        i * w / 80,
                        h * (0.48 + 0.116 * k + 0.062 * sin(i * 0.18 + k * 2) + 0.03 * sin(i * 0.34 + k)),
                    )
                    for i in range(81)
                ),
                (w, h),
            ],
            fill=col,
        )
    for x, y, r in [(0.12, 0.39, 0.115), (0.83, 0.32, 0.137), (0.97, 0.48, 0.09)]:
        col = "#365346"
        d.line([(x * w, 0.85 * h), (x * w, y * h)], fill=col, width=23)
        for i in range(-3, 4):
            cx = (x + i * 0.23 * r) * w
            cy = (y + i * i * 0.012) * h
            d.line([(x * w, (y + 0.27) * h), (cx, cy)], fill=col, width=13)
            d.ellipse((cx - 0.35 * r * w, cy - h * 0.075, cx + 0.35 * r * w, cy + h * 0.071), fill=col)

    def giraffe(x, y, s):
        col = "#653a2d"

        def point(a, b):
            return (w * x + a * w * 0.14 * s, h * y - b * h * 0.71 * s)

        def line(coords, width):
            d.line([point(*pt) for pt in coords], fill=col, width=int(width * s))

        for o in (0.04, 0.54):
            for step in (-0.05, 0.08):
                line([(o, 0.446), (o + step, 0)], 14)
        d.polygon(
            [
                point(*p)
                for p in [
                    (0, 0.44),
                    (0.02, 0.56),
                    (0.56, 0.61),
                    (0.692, 0.923),
                    (0.71, 1),
                    (0.76, 0.98),
                    (0.9, 0.934),
                    (0.87, 0.89),
                    (0.739, 0.898),
                    (0.63, 0.446),
                    (0.51, 0.35),
                    (0.18, 0.38),
                ]
            ],
            fill=col,
        )
        line([(0.02, 0.56), (-0.14, 0.42), (-0.12, 0.31)], 9)
        line([(0.72, 0.96), (0.69, 1.066)], 8)
        line([(0.74, 0.977), (0.76, 1.075)], 8)

    giraffe(0.31, 0.85, 1)
    giraffe(0.466, 0.86, 0.68)
    for i in range(4):
        x = w * (0.47 + i * 0.033)
        y = h * (0.18 + 0.095 * sin(i * 1.52))
        d.line([(x - 24, y - 10), (x, y + 4), (x + 18, y - 10)], fill="#774029", width=5)
    return im


def paint(src, out, rects):
    maps = [
        Image.open(src / f"{ZOO}_{key}.png").convert("RGB")
        for key in ("albedo", "normal", "orm", "emissive")
    ]

    def tile(k, color, light="#000000", rough=192, metal=0):
        x, y, w, h = rects[k]
        for m, data in zip(maps, [color, (128, 128, 255), (255, rough, metal), light]):
            m.paste(data, (x, y, x + w, y + h))

    for k, col in PALETTE.items():
        tile(k, col, "#672905" if k == "orange" else "#a3672c" if k == "bud" else "#000000")
    for k, col in [
        ("trim", "#22554b"),
        ("steel", "#293e3c"),
        ("soffit", "#e7b97e"),
        ("counter", "#744b36"),
        ("bronze", "#a35b39"),
        ("awning", "#ef963f"),
        ("silhouette", "#6e9b4d"),
        ("cap", "#ddbf8c"),
        ("interior", "#425043"),
        ("roof", "#33675b"),
        ("terracotta", "#c8663d"),
    ]:
        tile(k, col)
    # Coarse-cut stone reads through compression without a dark dotted grid.
    stone = Image.new("RGB", (256, 256), "#937a5e")
    d = ImageDraw.Draw(stone)
    rng = np.random.default_rng(6)
    for j in range(4):
        for i in range(-1, 3):
            x = i * 96 + 48 * (j % 2)
            y = 64 * j
            d.rounded_rectangle(
                [x + 3, y + 3, x + 95, y + 63],
                radius=5,
                fill=tuple(np.array([196, 164, 122]) + int(rng.integers(-15, 15))),
            )
            d.line([x + 9, y + 6, x + 89, y + 6], fill="#e3c999", width=3)
    for k in ("stone", "planter"):
        tile(k, stone)
    # Sun-bleached board and batten, with a shadow line on one edge.
    wood = Image.new("RGB", (256, 256), "#969470")
    d = ImageDraw.Draw(wood)
    for i, c in enumerate(["#8d906d", "#929475", "#949676", "#888c6b"]):
        x = i * 64
        d.rectangle((x, 0, x + 63, 255), fill=c)
        d.rectangle((x, 0, x + 5, 255), fill="#656c52")
        d.rectangle((x + 6, 0, x + 10, 255), fill="#b9af84")
    tile("stucco", wood)
    # Ticket glass with illustrated reflections, muntins and a lamp.
    glass = Image.new("RGB", (256, 256), "#204b50")
    d = ImageDraw.Draw(glass)
    d.polygon([(0, 178), (256, 43), (256, 168), (70, 256), (0, 256)], fill="#3e6864")
    d.polygon([(0, 138), (256, 5), (256, 25), (0, 157)], fill="#497275")
    d.rectangle((0, 199, 256, 256), fill="#18393f")
    d.line([(128, 0), (128, 68)], fill="#142d2d", width=6)
    d.polygon([(96, 93), (118, 67), (140, 67), (160, 93)], fill="#dc7b35")
    d.ellipse((104, 92, 152, 102), fill="#ffe9a9")
    glow = Image.new("RGB", (256, 256), "#331b12")
    for m in (glass, glow):
        d = ImageDraw.Draw(m)
        d.ellipse((107, 94, 149, 102), fill="#ffd178")
    tile("ticket_window", glass, glow, 93, 22)
    # Two painted backgrounds. Close-up type is modelled in relief.
    for k in ["zoo_sign", "zoo_sign_back"]:
        w, h = rects[k][2:]
        panel = Image.new("RGB", (w, h), PAPER)
        d = ImageDraw.Draw(panel)
        for x, s in [(0, 1), (w, -1)]:
            for j in range(3):
                d.polygon(
                    [
                        (x, h),
                        (x + s * (255 + j * 64), h),
                        (x + s * (151 + j * 56), h * (0.53 + j * 0.16)),
                        (x + s * 113, h * 0.75),
                        (x + s * 55, h * 0.31),
                        (x, h * 0.45),
                    ],
                    fill=["#c4d668", "#88b94f", "#639a47"][j],
                )
        for i in (0, 1, 2):
            d.arc((100 + i * 600, -h * 1.55, 803 + i * 600, h * 0.152), 0, 180, fill="#7d9a4d", width=6)
        if k == "zoo_sign_back":
            for label, a, b, key in LABELS:
                y1, y2 = (0.21, 0.868) if key == "ink" else (0.281, 0.716)
                panel.paste(
                    PALETTE[key],
                    (
                        int(w * (0.5 + a / 8.36)),
                        int(y1 * h),
                        int(w * (0.5 + a / 8.36)) + int(w * (b - a) / 8.36),
                        int(y1 * h) + int((y2 - y1) * h),
                    ),
                    text_mask(label).resize((int(w * (b - a) / 8.36), int((y2 - y1) * h))),
                )
        tile(k, panel, "#51401e" if k == "zoo_sign" else "#22190e")
    tile("frieze", illustration(2048, 568).resize((2048, 192)), "#301809")

    def sign(k, words, bg, ink):
        w, h = rects[k][2:]
        m = Image.new("RGB", (w, h), bg)
        mask = text_mask(words).resize((int(w * 0.81), int(h * 0.56)))
        m.paste(
            ink,
            (int(0.095 * w), int(0.22 * h), int(0.095 * w) + mask.width, int(0.22 * h) + mask.height),
            mask,
        )
        e = Image.new("RGB", (w, h), "black")
        e.paste(
            "#f9af62",
            (int(0.095 * w), int(0.22 * h), int(0.095 * w) + mask.width, int(0.22 * h) + mask.height),
            mask,
        )
        tile(k, m, e)

    sign("tickets_sign", "TICKETS", "#174e46", PAPER)
    sign("welcome", "SEE YOU SOON", "#174e46", PAPER)
    for m, key in zip(maps, ["albedo", "normal", "orm", "emissive"]):
        png(out / f"{ZOO}_{key}.png", m)
