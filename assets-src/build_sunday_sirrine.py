"""Sunday Rides • Sirrine Stadium, Greenville.

From repo root, python3 assets-src/build_sunday_sirrine.py --out build/poinsett/sirrine/out
or --check build/poinsett/sirrine/out. Requires numpy, Pillow and Shapely >= 2.1. Reuses the
indexed physics meshes and markers in the installed pair (or --source DIR).
The output pair is also a valid source. Reference photos inform proportions
only. All geometry, lettering and tile art are constructed here.
"""

import argparse
import hashlib
import json
import random
import struct
import sys
from itertools import pairwise
from math import ceil, cos, pi, sin, tau
from pathlib import Path

import numpy as np
import shapely as shp
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path("assets-src").resolve()))
from build_sunday_fluor import (
    REG,
    UV,
    C,
    I,
    P,
    Wall,
    between,
    blocks,
    color,
    face,
    mix,
    rgb,
    span,
    tile,
    typeface,
    up,
    world,
)
from validate_assets import accessor, read_glb, validate

NAME = "sirrine_stadium"
ROOT = Path("game/assets/v2/landmarks")
MAPS = ("albedo", "normal", "orm", "emissive")
CREAM = "fff4e2"
WHITE = "fff6dc"
INK = "223444"
IRON = "2c4149"
RED = "ba2c36"
OX = "731f2a"
GOLD = "f0b84f"
SAND = "c9af87"
CARDINAL = "d73b3c"
BRONZE = "6a3b21"
SLATE = "425765"
CONCRETE = "a59987"
LOW = False


def atlas():
    # Work at 2x the current 512px import limit. Extrude each region for
    # mipmaps, keep the layout's alpha and emission cells exclusive.
    rand = random.Random(1936)
    base = tile(1024, 1024, CREAM).convert("RGBA")
    orm = tile(1024, 1024, "ffce00")
    height = Image.new("L", base.size, 128)
    emit = tile(1024, 1024, "000000")

    def put(key, x, y, im, relief=None, rough=210, metal=0):
        REG[key] = (x, y, *im.size)
        for dst, src in [
            (base, im.convert("RGBA")),
            (orm, Image.new("RGB", im.size, (255, rough, metal))),
            (height, relief),
        ]:
            if src:
                pad = [(12, 12)] * 2 + ([(0, 0)] if src.mode != "L" else [])
                dst.paste(Image.fromarray(np.pad(np.asarray(src), pad, mode="edge")), (x - 12, y - 12))

    put("plain", 12, 12, tile(232, 232, "ffffff"))
    put("steel", 12, 268, tile(232, 232, "ffffff"), rough=140, metal=62)
    # A dedicatory tablet for the 1936 Furman opener remembered by the quest.
    im = tile(200, 200, "473455")
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, 196, 196), outline=rgb(GOLD), width=5)
    typeface(im, "FURMAN", (20, 18, 160, 31), WHITE, True)
    typeface(im, "1936", (33, 73, 134, 52), GOLD, True)
    typeface(im, "FIRST GAME", (19, 153, 162, 23), WHITE)
    put("tablet", 12, 12, im.resize((119, 119)))
    REG["plain"] = (148, 148, 96, 96)

    put("lamp", 524, 524, tile(232, 232, "fff0cf"), rough=90)
    emit.paste(rgb("ffefcb"), (512, 512, 768, 768))
    # Chipped fieldstone with short and long courses, broken corners,
    # chamfer highlights, inset joints and independent relief.
    for key, x, y, rows, palette, mortar in [
        (
            "stone",
            268,
            12,
            9,
            ["99775d", "998b7a", "b89875", "a59b86", "746354", "be9f83", "827c72"],
            "594b46",
        ),
        ("brick", 524, 12, 16, ["9a4c39", "b25a3e", "bd6c4b", "944033", "b4624c"], "ceab86"),
        ("slate", 780, 524, 12, ["304151", "455466", "3c4b5a", "324455"], "1e2a39"),
        ("paver", 12, 524, 10, ["b57252", "b56649", "c67a5c", "c38863"], "864937"),
    ]:
        im = tile(232, 232, mortar)
        relief = Image.new("L", im.size, 30)
        d = ImageDraw.Draw(im)
        for j in range(rows):
            a, b = round(j * 232 / rows), round((j + 1) * 232 / rows) - 2
            left = -20 * (j % 2)
            while left < 232:
                step = rand.randint(25, 61) if key == "stone" else (46 if key == "paver" else 39)
                l, r = left + 1, left + step - 2
                t = rand.randint(2, 6) if key == "stone" else 1
                pts = [
                    (l, a + t),
                    (l + t, a),
                    (r - t, a),
                    (r, a + t // 2),
                    (r, b - t),
                    (r - t, b),
                    (l + t, b),
                    (l, b - t // 2),
                ]
                c = rand.choice(palette)
                d.polygon(pts, rgb(c))
                d.line(pts[:4], color(c, 1.25), 2)
                d.line(pts[4:], color(c, 0.7), 2)
                if key == "stone":
                    d.polygon([(l + t, a + 3), (r - t, a + 3), (l + 4, b - 6)], color(c, 1.08))
                ImageDraw.Draw(relief).polygon(pts, rand.randint(115, 158))
                left += step
        put(key, x, y, im, relief)
    im = tile(232, 232, "f6ead2")
    d = ImageDraw.Draw(im)
    for y in range(0, 232, 16):
        d.line((0, y, 231, y), rgb("bcac99"), 2)
        d.line((0, y + 3, 231, y + 3), rgb("fff9e8"), 2)
    put("siding", 780, 12, im)
    im = tile(232, 232, INK)
    d = ImageDraw.Draw(im)
    for y in range(232):
        d.line((0, y, 231, y), color("93bac2", 1 - 0.003 * y))
    for j in range(12):
        x = j * 22
        d.ellipse(
            (x - 27, rand.randint(115, 170), x + 24, 289), rgb(rand.choice(["385154", "344953", "37444b"]))
        )
    for x in [32, 64, 201]:
        d.polygon([(x, 0), (x + 19, 0), (x - 52, 143), (x - 71, 143)], rgb("92b1b6"))
    put("glass", 268, 268, im, rough=82, metal=38)
    y, x = np.indices((232, 232))
    a = tile(232, 232, "63777b")
    a.putalpha(Image.fromarray(np.uint8(((abs((x + y) % 29 - 14) < 2) | (abs((x - y) % 29 - 14) < 2)) * 255)))
    put("wire", 524, 268, a)
    for j, words in enumerate(["TICKETS", "HOME", "VISITORS"]):
        im = tile(232, 61, RED if j != 2 else INK)
        typeface(im, words, (19, 12, 194, 37), WHITE, True)
        put(words, 780, 268 + j * 85, im)
    im = tile(232, 232, RED)
    d = ImageDraw.Draw(im)
    for r, c in [(114, OX), (107, CREAM), (97, RED)]:
        d.ellipse((116 - r, 116 - r, 116 + r, 116 + r), rgb(c))
    typeface(im, "G", (55, 54, 132, 136), OX, True)
    typeface(im, "G", (50, 47, 132, 136), WHITE, True)
    put("crest", 268, 524, im)
    for i, words in enumerate(["GREENVILLE", "RED RAIDERS"]):
        im = tile(488, 104, RED)
        d = ImageDraw.Draw(im)
        for y in [3, 96]:
            d.rectangle((0, y, 487, y + 5), rgb(WHITE))
        typeface(im, words, (26, 25, 446, 65), OX, True)
        typeface(im, words, (21, 19, 446, 65), WHITE, True)
        put(words, 12, 780 + 128 * i, im)
    im = tile(488, 232, OX)
    d = ImageDraw.Draw(im)
    d.rectangle((2, 2, 485, 229), outline=rgb(GOLD), width=4)
    typeface(im, "G R E E N V I L L E", (50, 15, 388, 33), WHITE, True)
    typeface(im, "RED RAIDERS", (69, 184, 350, 33), WHITE, True)
    d.rectangle((14, 58, 473, 175), rgb("172835"))
    for x, word in [(29, "HOME"), (180, "PERIOD"), (327, "GUEST")]:
        typeface(im, word, (x, 69, 126, 20), CREAM)
        d.rectangle((x, 99, x + 126, 163), rgb("101a22"))
    put("board", 524, 780, im)
    dy, dx = np.gradient(np.asarray(height.filter(ImageFilter.GaussianBlur(1.8)), float))
    normal = np.stack([-dx, dy, np.full_like(dx, 64)], axis=-1)
    normal = Image.fromarray(
        np.uint8(127.5 + 127.5 * normal / np.linalg.norm(normal, axis=-1, keepdims=True))
    )
    return base, normal, orm, emit


# Hand-drawn stadium capitals. Each point is a pair of grid coordinates.
GLYPHS = {
    "S": "876929070625658482602002",
    "I": "0989 4940 0080",
    "R": "00096987856505 4480",
    "N": "00098089",
    "E": "89090080 0575",
    "T": "0989 4940",
    "A": "00395980 1363",
    "D": "00095987825000",
    "U": "090220608289",
    "M": "0009448980",
    "0": "022060828769290702",
    "1": "17294940 1070",
    "2": "0729698786550080",
    "3": "096987856525 65826000",
    "4": "6960 690383",
    "5": "89090565826000",
}


def letter(ch, project, ink, stroke=0.93, sides=None):
    paths = [shp.LineString([(int(x), int(y)) for x, y in zip(s[::2], s[1::2])]) for s in GLYPHS[ch].split()]
    poly = shp.union_all(
        [p.buffer(stroke, cap_style="square", join_style="mitre", mitre_limit=1.6) for p in paths]
    ).simplify(0.018)
    for tri in shp.constrained_delaunay_triangles(poly).geoms:
        if tri.area > 0.0001:
            face([project(x, y, 0) for x, y in shp.orient_polygons(tri).exterior.coords[:-1]], ink)
    if sides:
        for ring in [poly.exterior, *poly.interiors]:
            for a, b in zip(ring.coords, ring.coords[1:]):
                face([project(*a, 0), project(*b, 0), project(*b, -0.092), project(*a, -0.092)], sides)


def inscription(w):
    for j, c in enumerate("SIRRINE STADIUM"):
        if c == " ":
            continue
        u = (j - 7) * 0.815

        def at(x, y, d, u=u):
            return w.p(u + (x - 4) * 0.061, 5.72 + y * 0.068, 0.694 + d)

        letter(c, at, "503328" if LOW else "583225", 1.26, None if LOW else "593526")
        if not LOW:
            letter(c, lambda x, y, d: at(x, y, d + 0.011), "f6bf65", 0.73)


def masonry(w, y, d, width, h, mat="stone", tile_width=4.2):
    nx = max(1, round(width / tile_width))
    ny = max(1, round(h / 2.75))
    for i in range(nx):
        for j in range(ny):
            a, b = width / nx, h / ny
            w.panel(
                (i + 0.5 - nx / 2) * a,
                y + (j + 0.5) * b,
                d,
                a,
                b,
                mat,
                (0.65, 0.65, 1, 1) if not j else (1, 1, 0.91, 0.91),
                (0, 0, min(1, a / tile_width), min(1, b / 2.75)),
            )


def slab(x0, x1, z0, z1, y, mat, shade=1):
    face([(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)], mat, shade)


def paving(x0, x1, z0, z1, y, mat):
    nx, nz = max(1, round((x1 - x0) / 4)), max(1, round((z1 - z0) / 3))
    a, b = (x1 - x0) / nx, (z1 - z0) / nz
    for i in range(nx):
        for j in range(nz):
            slab(x0 + i * a, x0 + (i + 1) * a, z0 + j * b, z0 + (j + 1) * b, y, mat)


def pier(w, u, height, d, width, depth):
    # Mortar courses run level around all four returns, including narrow piers.
    for t in [-1, 1]:
        w.panel(
            u,
            height / 2,
            d + t * depth / 2,
            width,
            height,
            "stone",
            (0.71, 0.71, 1, 1),
            (0, 0, width / 3.25, min(1, height / 2.9)),
        )
        face(
            [
                w.p(u + t * width / 2, y, d + v * depth / 2)
                for v, y in [(-1, 0), (1, 0), (1, height), (-1, height)]
            ],
            "stone",
            (0.64, 0.64, 0.94, 0.94),
            (0, 0, depth / 3.25, min(1, height / 2.9)),
        )


def garden(x, z):
    # Shrubs and clusters of azaleas beside the ticket windows.
    rng = random.Random(round(x * 51))

    def bloom(u, y, v, r, h, sides, c):
        def ring(i, t, b):
            a = tau * i / sides
            return (u + cos(a) * r * t, y + h * b, v + sin(a) * r * t)

        for j in range(sides):
            a, b = ring(j, 1, 0.54), ring(j + 1, 1, 0.54)
            face([a, b, ring(j + 1, 0.74, 0), ring(j, 0.74, 0)], c, (0.77, 0.77, 0.33, 0.33))
            face([b, a, ring(j, 0.49, 0.94), ring(j + 1, 0.49, 0.94)], c, (0.81, 0.81, 1, 1))
            face([ring(j + 1, 0.49, 0.94), ring(j, 0.49, 0.94), (u, y + h, v)], c)

    pier(world, x, 0.45, z, 1.65, 1.37)
    world.box(x, 0.48, z, 1.84, 0.14, 1.53, SAND)
    for i in [-1, 0, 1]:
        bloom(x + i * 0.48, 0.54, z, 0.57, 0.57 if i else 0.86, 6, "79a654" if i else "5e934b")
    if not LOW:
        for i in range(12):
            a = tau * i / 12
            bloom(
                x + 0.81 * cos(a),
                rng.uniform(0.79, 0.99),
                z + 0.44 * sin(a),
                0.138,
                0.18,
                4,
                rng.choice([CARDINAL, "f0937d", "f85c62", WHITE]),
            )


def gate():
    # Three true through-arches. Keep the original spring, radius and jambs.
    for x in [-8.1, -2.7, 2.7, 8.1]:
        world.box(x, 3.52, -82, 1.4, 7.04, 1.2, CREAM)
        pier(world, x, 0.70, -82, 1.54, 1.34)
        world.box(x, 0.74, -82, 1.61, 0.12, 1.42, SAND)
        world.box(x, 3.16, -82, 1.49, 0.15, 1.32, "d7bf9a")
    for y, width, h, d, c in [
        (6.8, 17.7, 0.09, 1.24, SAND),
        (7.01, 17.89, 0.19, 1.38, "dfc7a3"),
        (7.18, 18.11, 0.16, 1.58, WHITE),
        (7.29, 18.15, 0.07, 1.60, SLATE),
    ]:
        world.box(0, y, -82, width, h, d, c)
    for side in [-1, 1]:
        w = Wall(0, -82, pi if side < 0 else 0)
        inscription(w)
        n = 12 if LOW else 24
        for u in [-5.4, 0, 5.4]:

            def pt(i, r, d, n=n, w=w, u=u):
                a = pi * i / n
                return w.p(u - r * cos(a), 3.2 + r * sin(a), d)

            for j in range(n):
                a, b = pt(j, 2, 0.6), pt(j + 1, 2, 0.6)
                face([a, b, (b[0], 7.04, b[2]), (a[0], 7.04, a[2])], CREAM)
                if side < 0:
                    face([b, a, pt(j, 2, -0.6), pt(j + 1, 2, -0.6)], "c7af8f", (0.89, 0.89, 0.76, 0.76))
                # Thin limestone reveals below the plain stucco spandrel.
                radius = 2.29 if j in [n // 2 - 1, n // 2] else 2.18
                face(
                    [pt(j, 2, 0.619), pt(j + 1, 2, 0.619), pt(j + 1, radius, 0.619), pt(j, radius, 0.619)],
                    ["e0caa6", "edd6b4"][j % 2],
                )
            if side < 0:
                continue
            w.box(u, 3.38, 0, 4, 0.17, 0.14, IRON)
            if not LOW:
                for j in range(-7, 8):
                    x = j * 0.245
                    h = 3.2 + (4 - x * x) ** 0.5
                    w.box(u + x, (3.4 + h) * 0.5, 0, 0.034, h - 3.4, 0.04, IRON)
                w.box(u, 3.68, 0, 3.8, 0.05, 0.06, IRON)
            # Folded iron gates sit just inside the reveal.
            for t in [-1, 1]:
                x = u + t * 1.943
                for y in [0.17, 0.47, 2.87, 3.16]:
                    w.box(x, y, -0.51, 0.06, 0.055, 1.86, IRON)
                for j in range(2 if LOW else 11):
                    z = 0.4 - j * 1.83 / (1 if LOW else 10)
                    w.box(x, 1.63, z, 0.045, 3.13, 0.045, IRON)
                w.box(x, 1.5, 0.42, 0.085, 0.18, 0.09, GOLD)
        for u in [-2.7, 2.7]:
            w.box(u, 1.63, 0.624, 0.67, 0.92, 0.06, BRONZE)
            w.box(u, 1.63, 0.664, 0.59, 0.84, 0.023, GOLD)
            w.panel(u, 1.75, 0.68, 0.49, 0.49, "tablet" if u < 0 else "crest")
            for k in range(3):
                w.panel(u, 1.43 - 0.063 * k, 0.68, 0.31, 0.024, BRONZE)
    paving(-23, 23, -88, -72, 0.031, "paver")
    paving(-10, 10, -72, -68, 0.031, "paver")
    for z in [-87.7, -83.5, -72.3]:
        slab(-23, 23, z - 0.18, z + 0.18, 0.046, "ddbf97")
    for x in [-9, -2.7, 2.7, 9]:
        slab(x - 0.15, x + 0.15, -88, -72, 0.051, "ddbf97")
    # Pair of open timber trellises seen behind the arch from the street.
    for side in [-1, 1]:
        cx = side * 6.2
        for x in [cx - 2.9, cx + 2.9]:
            for z in [-73.7, -71.3]:
                pier(world, x, 3, z, 0.5, 0.5)
                pier(world, x, 0.86, z, 0.71, 0.71)
                world.box(x, 0.87, z, 0.76, 0.12, 0.76, SAND)
                world.box(x, 2.96, z, 0.76, 0.21, 0.76, SAND)
        for z in [-73.7, -71.3]:
            world.box(cx, 3.16, z, 7.3, 0.28, 0.22, "593931")
        for j in range(11 if not LOW else 6):
            world.box(cx - 3.45 + j * (0.69 if not LOW else 1.38), 3.39, -72.5, 0.14, 0.22, 3.7, "775035")
    for side in [-1, 1]:
        x = side * 14.8
        ticket(x)
        for u in [10.05, 19.56, 21.45]:
            garden(side * u, -83.49)
        # Terrace lights and historic low timber shade over the inside walk.
        for dx in [-2.9, 0, 2.9]:
            u = cx + dx
            world.rod((u, 3.36, -74.12), (u, 2.97, -74.12), 0.039, IRON, 5)
            world.rod((u, 3.05, -74.12), (u, 2.91, -74.12), 0.065, SLATE, 8, 0.265)
            world.rod((u, 2.91, -74.12), (u, 2.76, -74.12), 0.17, "ffdd94", 8, 0.09, True)
        w, width = between((side * 20, 0, -79), (side * 55, 0, -63))
        for d in [-0.21, 0.21]:
            masonry(w, 0, d, width, 1.32)
        w.box(0, 1.39, 0, width, 0.15, 0.54, SAND)
        for j in range(7):
            u = width * (j / 6 - 0.5)
            pier(w, u, 1.52, 0, 0.65, 0.67)
            w.box(u, 1.57, 0, 0.8, 0.16, 0.8, CREAM)


def ticket(x):
    # Hipped roofs, lap siding over capped masonry and ticket grilles.
    for i in range(4):
        w = Wall(x, -78, i * pi / 2)
        width = 10.6 if i % 2 == 0 else 9
        d = 4.5 if i % 2 == 0 else 5.3
        masonry(w, 0, d, width, 0.81)
        w.box(0, 0.84, d, width + 0.08, 0.1, 0.16, SAND)
        for j in range(3):
            w.panel((j - 1) * width / 3, 2.1, d, width / 3, 2.56, "siding", (1, 1, 0.77, 0.77))
        for u in [-width / 2, width / 2]:
            w.box(u, 2.1, d, 0.15, 2.54, 0.18, WHITE)
        if i == 2:
            w.box(0, 2.9, d + 0.05, 3.56, 0.66, 0.12, BRONZE)
            w.panel(0, 2.9, d + 0.124, 3.41, 0.56, "TICKETS")
            for u in [-3, 0, 3]:
                w.box(u, 1.69, d + 0.052, 1.93, 1.58, 0.13, IRON)
                w.panel(u, 1.7, d + 0.13, 1.69, 1.37, "glass")
                w.box(u, 0.97, d + 0.17, 2.13, 0.14, 0.52, SAND)
                for y in [2.44, 2.03]:
                    w.box(u, y, d + 0.16, 1.96, 0.085, 0.12, BRONZE)
                if LOW:
                    continue
                for j in range(-4, 5):
                    w.box(u + 0.18 * j, 1.72, d + 0.17, 0.027, 1.36, 0.041, IRON)
                w.box(u, 1.19, d + 0.197, 0.65, 0.37, 0.04, INK)
                w.box(u, 1.38, d + 0.205, 0.71, 0.042, 0.056, GOLD)
                for t in [-1, 1]:
                    w.box(u + t * 0.99, 1.68, d + 0.084, 0.11, 1.64, 0.15, WHITE)
            for u in [-4.42, 4.42]:
                w.box(u, 2.12, d + 0.11, 0.35, 0.63, 0.24, IRON)
                w.box(u, 2.14, d + 0.16, 0.28, 0.45, 0.23, "ffda85")
        else:
            for u in [-2.45, 2.45]:
                if i == 0:
                    w.box(u, 1.28, d + 0.08, 1.55, 2.56, 0.17, INK)
                    w.box(u, 1.2, d + 0.18, 1.32, 2.4, 0.08, RED)
                    w.panel(u, 1.75, d + 0.23, 1.01, 0.89, "glass")
                    w.box(u - 0.4, 1.09, d + 0.25, 0.25, 0.06, 0.09, GOLD)
                else:
                    w.box(u, 1.92, d + 0.03, 1.26, 1.49, 0.15, IRON)
                    w.panel(u, 1.92, d + 0.12, 1.1, 1.32, "glass")
                    w.box(u, 1.92, d + 0.13, 0.06, 1.32, 0.08, WHITE)
                    w.box(u, 1.99, d + 0.13, 1.1, 0.06, 0.08, WHITE)
        a, b = w.p(-width / 2 - 0.41, 3.43, d + 0.41), w.p(width / 2 + 0.41, 3.43, d + 0.41)
        end = [w.p(0, 5.36, 2.4)] if i % 2 else [w.p(2.4, 5.36, 0), w.p(-2.4, 5.36, 0)]
        face([a, b, *end], "slate")
        span(a, end[-1], 0.082, SLATE)
    world.box(x, 3.32, -78, 11.42, 0.22, 9.82, "e0c9a3")
    world.box(x, 3.41, -78, 11.48, 0.1, 9.88, INK)
    world.box(x, 5.35, -78, 4.86, 0.15, 0.18, SLATE)
    for t in [-1, 1]:
        world.box(x + t * 2.6, 4.93, -79, 0.84, 0.85, 0.75, SLATE)
        world.box(x + t * 2.6, 5.36, -79, 0.94, 0.1, 0.85, IRON)


def stripe(u, v, w, h, y, c):
    slab(u - w / 2, u + w / 2, v - h / 2, v + h / 2, y, c)


def field():
    for j in range(20):
        z = -45.72 + j * 4.572
        slab(-24.384, 24.384, z, z + 4.572, 0.008, ["659752", "74a05a"][j % 2], (0.93, 0.98, 1, 0.94))
    for j in range(21):
        stripe(0, -45.72 + j * 4.572, 48.8, 0.134, 0.024, WHITE)
    for k in range(1, 100):
        if k % 5 == 0:
            continue
        for x in [-23.5, -8.128, 8.128, 23.5]:
            stripe(x, -45.72 + k * 0.9144, 0.68, 0.089, 0.023, WHITE)
    for t in [-1, 1]:
        stripe(24.39 * t, 0, 0.28, 110, 0.028, WHITE)
        stripe(0, 54.864 * t, 49, 0.22, 0.028, WHITE)
        # Read from midfield, with a block monogram facing the press stand.
        face(
            [
                (t * x, 0.008, t * z)
                for x, z in [(-24.384, -45.72), (24.384, -45.72), (24.384, -54.864), (-24.384, -54.864)]
            ],
            "GREENVILLE" if t > 0 else "RED RAIDERS",
        )
        for j in range(1, 10):
            z = 9.144 * (j - 5)
            for i, ch in enumerate(str(min(j, 10 - j) * 10)):
                letter(
                    ch,
                    lambda x, y, d, t=t, i=i, z=z: (
                        t * (20.76 - y * 0.198),
                        0.038,
                        z - t * ((x - 4) * 0.127 + (i - 0.5) * 1.74),
                    ),
                    WHITE,
                )
            if j != 5:
                sign = 1 if j > 5 else -1
                face(
                    [
                        (t * (20 + dx), 0.029, z + sign * dz)
                        for dx, dz in [(-0.38, 1.88), (0.38, 1.88), (0, 2.58)]
                    ],
                    WHITE,
                )
        # Yellow Y posts and cardinal pads.
        z = 56.5 * t
        world.rod((0, 0, z), (0, 3.05, z), 0.105, "ffbd24", 8)
        world.rod((0, 0.02, z), (0, 1.97, z), 0.27, RED, 8, cap=True)
        for y in [0.22, 1.77]:
            world.rod((0, y, z), (0, y + 0.087, z), 0.278, WHITE, 8)
        world.rod((-2.92, 3.05, z), (2.92, 3.05, z), 0.091, "ffbd24", 6)
        for x in [-2.82, 2.82]:
            world.rod((x, 3.05, z), (x, 8.3, z), 0.08, "ffbd24", 6, cap=True)
            face([(x, 8.11, z), (x, 8.31, z), (x + 0.76, 8.22, z + 0.17)], RED)
        for x in [-24.61, 24.61]:
            for y in [45.72, 54.864]:
                world.box(x, 0.27, t * y, 0.17, 0.54, 0.17, "f97429")
    # Cut the roundel out of a square atlas tile without an alpha fringe.
    for j in range(32):

        def p(i):
            return (5.34 * cos(tau * i / 32), 0.044, 5.34 * sin(tau * i / 32))

        points = [(0, 0.044, 0), p(j + 1), p(j)]
        face(points, "crest")
        for k, (x, _, z) in enumerate(points):
            UV[len(UV) - 3 + k] = ((384 + z * 21.38) / 1024, (640 - x * 21.38) / 1024)


def board():
    w = Wall(0, 74, pi)
    for x in [-4, 4]:
        w.box(x, 1.6, 0, 0.51, 3.2, 0.51, SLATE)
        pier(w, x, 1.22, 0, 0.89, 0.9)
        w.box(x, 1.29, 0, 1, 0.16, 1, SAND)
    w.box(0, 5.6, 0, 13, 6, 0.8, INK)
    w.panel(0, 5.6, 0.432, 12.68, 5.73, "board")
    for h in [2.6, 8.6]:
        w.box(0, h, 0, 13.44, 0.21, 1.05, RED)
    w.box(0, 8.79, 0, 13.56, 0.18, 1.18, CREAM)
    for j in range(-3, 4):
        w.box(j * 2, 5.6, -0.46, 0.14, 5.96, 0.16, SLATE)
    w = Wall(0, 74.62)
    w.box(0, 5.6, 0, 10.28, 2.52, 0.15, RED)
    w.panel(0, 5.6, 0.09, 10, 2.28, "GREENVILLE")


def poles():
    for side in [-1, 1]:
        for t in [-1, 1]:
            w = Wall(side * 56, t * 54, side * pi / 2 - t * side * 0.60)
            w.rod((0, 0, 0), (0, 25.42, 0), 0.33, ("steel", "81969f"), 6 if LOW else 10, 0.179)
            w.rod((0, 0, 0), (0, 1.96, 0), 0.51, CONCRETE, 8, 0.43, True)
            w.box(0, 23.14, -0.24, 6.24, 0.17, 1.18, SLATE)
            for x in [-2.69, 2.69]:
                w.box(x, 24.42, -0.13, 0.11, 2.51, 0.14, IRON)
                w.rod((0, 21, 0), (x, 23.14, 0), 0.078, SLATE, 4)
            for y in [23.88, 25.09]:
                w.box(0, y, 0, 6, 0.18, 0.21, SLATE)
                for j in range(-2, 3):
                    x = j * 1.17
                    if LOW:
                        w.box(x, y, 0.25, 1.08, 1.2, 0.52, INK)
                        w.panel(x, y - 0.06, 0.53, 0.84, 0.79, "lamp")
                        continue
                    # Raked reflector buckets and a short brow over each lens.
                    w.box(x, y + 0.54, 0.3, 1.10, 0.12, 0.98, SLATE)

                    def ring(r, d, i, w=w, x=x, y=y):
                        a = i * pi / 5
                        return w.p(
                            x + r * cos(a), y + r * sin(a) * 0.925 - (d - 0.31) * 0.38, d + r * sin(a) * 0.38
                        )

                    for i in range(10):
                        for r, d, s, e, m in [(0.23, -0.1, 0.55, 0.6, SLATE), (0.55, 0.6, 0.45, 0.62, INK)]:
                            face([ring(r, d, i), ring(r, d, i + 1), ring(s, e, i + 1), ring(s, e, i)], m)
                        face([ring(0.45, 0.62, i), ring(0.45, 0.62, i + 1), ring(0, 0.62, i)], "lamp")


def sx(t, r, z):
    return t * (29.5 + 0.78 * r + 5 * (z / 60) ** 2)


def tier(t, r, z, height):
    return (sx(t, r, z), height, z)


def guard(a, b, spacing=2):
    n = ceil(np.linalg.norm(np.subtract(b, a)) / spacing)
    span(up(a, 1.04), up(b, 1.04), 0.057, IRON)
    if LOW:
        # A single upright at each end keeps the rail supported in silhouette.
        for v in (a, b):
            span(v, up(v, 1.05), 0.05, IRON)
        return
    span(up(a, 0.54), up(b, 0.54), 0.029, SLATE)
    for i in range(n + 1):
        v = mix(a, b, i / n)
        span(v, up(v, 1.05), 0.046, IRON)


def access(t, z):
    x = sx(t, 28, z)
    w = Wall(x, z, -t * pi / 2)
    w.box(0, 3.47, 0, 4.34, 0.54, 0.82, RED)
    w.box(0, 3.79, 0, 4.54, 0.16, 1.04, CREAM)
    w.panel(0, 3.47, 0.431, 2.09, 0.45, "HOME" if t < 0 else "VISITORS")
    for s in [-1, 1]:
        pier(w, 1.8 * s, 3.22, 0, 0.55, 0.72)
        pier(w, 1.8 * s, 0.64, 0, 0.74, 0.85)
        w.box(1.8 * s, 0.66, 0, 0.8, 0.11, 0.88, SAND)
        w.box(1.8 * s, 3.13, 0, 0.77, 0.16, 0.95, SAND)
        a, b = tier(t, 15, z + s * 1.5, 5.02), tier(t, 28, z + s * 1.5, 0.012)
        guard(tier(t, 0, z + s * 1.5, 0.23), a)
        guard(a, tier(t, 28, z + s * 1.5, 9.18))
        guard(a, b)
        # Closed masonry cheeks beside the ramp, narrowing toward the landing.
        for j in range(3):
            p, q = mix(a, b, j / 3), mix(a, b, (j + 1) / 3)
            face([p, q, up(q, -min(0.37, q[1])), up(p, -0.37)], CONCRETE)
            # Divide at the landing height. Within each half, courses follow
            # world height, including where a course ends in the sloped wall.
            for direction, rise in [(-1, 5.008), (1, 4.16)]:
                for k in range(j + 1):

                    def point(col, level, direction=direction, rise=rise, s=s):
                        return tier(t, 15 + 13 * col / 3, z + s * 1.5, 5.02 + direction * rise * level / 3)

                    quad = [point(j, k), point(j + 1, k), point(j + 1, k + 1)]
                    if k < j:
                        quad.append(point(j, k + 1))
                    face(quad, "stone", 0.66 + 0.05 * k * direction, (0, 0, 1, 0.65))
    for j in range(4):
        face(
            [
                tier(t, 15 + 13 * k / 4, z + s * 1.5, 5.02 + (0.012 - 5.02) * k / 4)
                for k, s in [(j, -1), (j + 1, -1), (j + 1, 1), (j, 1)]
            ],
            "paver",
        )


def stand(t):
    for z in [-30, 0, 30]:
        access(t, z)
    for section, c in enumerate([-45, -15, 15, 45]):
        ends = [c - 15 + (1.5 if section else 0), c + 15 - (1.5 if section < 3 else 0)]
        # Two half-sections with their own stair aisle and a descending handrail.
        breaks = [ends[0], c - 0.87, c + 0.87, ends[1]]
        if not LOW:
            breaks.extend([c - 7.5, c + 7.5])
        if section < 3:
            breaks.append(c + 16.5)
        breaks.sort()
        guard(tier(t, 0, c, 0.23), tier(t, 28, c, 9.18))
        for p, q in pairwise(breaks):
            cut = p >= c + 13.5
            aisle = cut or p == c - 0.87
            rows = 15 if cut else 28

            def band(r, s, y, h, mat, shade=1, p=p, q=q):
                pts = [tier(t, r, p, y), tier(t, r, q, y), tier(t, s, q, h), tier(t, s, p, h)]
                face(pts if t > 0 else pts[::-1], mat, shade)

            if LOW:
                band(0, rows, 0.22, 0.22 + 0.32 * rows, CONCRETE if aisle else "736f67")
            for i in range(rows):
                y = 0.22 + 0.32 * i
                if not LOW:
                    band(i, i + 1, y, y, "baaa90" if aisle else "a59f93", (0.96, 0.96, 0.61, 0.61))
                    band(i, i, y - (0.32 if i else 0.22), y, "817665" if aisle else "89837d")
                if aisle:
                    if not LOW:
                        band(i, i + 0.15, y + 0.012, y + 0.012, CREAM)
                    continue
                reserved = t < 0 and abs((p + q) / 2) < 14 and 9 <= i < 18
                seat = RED if reserved else ("steel", "c2d1d2" if i % 2 else "ccdad7")
                y += 0.42
                band(i + 0.30, i + 0.89, y, y, seat, (1, 1, 0.81, 0.81))
                if LOW:
                    continue
                band(i + 0.30, i + 0.30, y - 0.083, y, OX if reserved else "8599a1")
                band(i + 0.89, i + 0.89, y - 0.083, y, OX if reserved else "8599a1")
                if reserved:
                    band(i + 0.86, i + 0.98, y, y + 0.32, CARDINAL)
                    band(i + 0.96, i + 1, y + 0.32, y + 0.32, RED)
                # Folded bench brackets, spaced along each aluminium extrusion.
                for z in [p + 0.32, (p + q) / 2, q - 0.32]:
                    a = mix(tier(t, i + 0.57, p, y), tier(t, i + 0.57, q, y), (z - p) / (q - p))
                    b = up(a, -0.42)
                    face([a, b, (b[0] + t * 0.13, b[1], z), (a[0] + t * 0.13, y, z)], SLATE)
                    face([a, b, (b[0], b[1], z + 0.079), (a[0], y, z + 0.079)], IRON)
            if cut:
                continue
            # Retaining base, paired rear columns and a tapered concrete raker.
            a, b = tier(t, 28, p, 0), tier(t, 28, q, 0)
            w, width = between(a, b)
            masonry(w, 0, 0, width, 1.34)
            w.box(0, 1.39, 0, width, 0.16, 0.39, SAND)
            w.box(0, 8.98, 0, width, 0.43, 0.42, CONCRETE)
            guard(up(a, 9.16), up(b, 9.16))
            if not aisle:
                z = (p + q) / 2
                w.box(0, 4.49, 0, 0.42, 8.98, 0.49, "9e9485")
                w.box(0, 8.47, 0, 1.07, 0.54, 0.64, "b4a48f")
                span(tier(t, 1, z, 0.31), w.p(0, 8.62), 0.31, "998f82")
                if not LOW:
                    span(w.p(0, 5.8), w.p(width * 0.41, 8.86), 0.16, "9e9485")
                    span(w.p(0, 5.8), w.p(-width * 0.41, 8.86), 0.16, "9e9485")
            w, width = between(tier(t, 0, p, 0), tier(t, 0, q, 0))
            w.panel(0, 0.34, 0, width, 0.68, RED)
            w.box(0, 0.66, 0, width, 0.072, 0.17, WHITE)
            if not aisle:
                w.panel(0, 0.34, 0.014 * t, 0.58, 0.58, "crest")
        # Collegiate banners and overlooks along the sky line.
        for s in [-1, 1]:
            z = c + s * 7.5
            x = sx(t, 28, z)
            w = Wall(x, z, t * pi / 2)
            w.box(0, 9.63, 0, 4.21, 1.08, 0.21, RED)
            w.panel(0, 9.63, 0.13, 4.09, 0.97, "RED RAIDERS" if t < 0 else "GREENVILLE")
            w.panel(0, 9.63, -0.13, 4.09, 0.97, "GREENVILLE", uv=(1, 0, 0, 1))
            if abs(z) < 11 and t < 0:
                continue
            w.rod((0, 9, 0), (0, 13, 0), 0.054, IRON, 5)
            for j in range(5):

                def tip(k, sign, w=w):
                    return w.p(k * 0.6, 12.24 + sign * 0.65 * (1 - k / 5) - k * 0.054, 0.18 * sin(k * 1.8))

                pts = [tip(j, -1), tip(j + 1, -1), tip(j + 1, 1), tip(j, 1)]
                if j == 4:
                    pts.pop(2)
                face(pts, WHITE if j == 1 else RED)
    # Stone end walls following the slope, with a sloping coping and rails.
    for z in [-60, 60]:
        for i in range(7):
            a, b = tier(t, 4 * i, z, 0), tier(t, 4 * i + 4, z, 0)
            y = 0.22 + i * 1.28
            for j in range(i + 1):
                face(
                    [
                        up(a, j * 1.28),
                        up(b, j * 1.28),
                        up(b, (j + 1) * 1.28 if j < i else y + 1.28),
                        up(a, (j + 1) * 1.28 if j < i else y),
                    ],
                    "stone",
                )
        a, b = tier(t, 0, z, 0.22), tier(t, 28, z, 9.18)
        span(a, b, 0.159, SAND)
        guard(a, b)


def buildings():
    # West press box. Projecting instrument windows and a hipped metal roof.
    w = Wall(-52, 0, -pi / 2)
    w.box(0, 11, 0, 22, 4, 7, "dfc9aa")
    for d in [3.56, -3.56]:
        w.box(0, 9.75, d, 22, 1.5, 0.25, RED)
        w.box(0, 11.70, d, 21.54, 2, 0.25, INK)
        for j in range(11):
            u = (j - 5) * 1.935
            w.panel(u, 11.69, d * 1.04, 1.79, 1.73, "glass")
            w.box(u, 12.13, d * 1.045, 1.86, 0.054, 0.09, CREAM)
        w.box(0, 10.55, d, 22.15, 0.13, 0.59, SAND)
        w.panel(0, 9.77, d * 1.044, 6, 1.15, "GREENVILLE", uv=(0, 0, 1, 1) if d > 0 else (1, 0, 0, 1))
        for x in [-6, 6]:
            w.panel(x, 9.77, d * 1.044, 1.17, 1.17, "crest", uv=(0, 0, 1, 1) if d > 0 else (1, 0, 0, 1))
    w.box(0, 13, 0, 23.13, 0.3, 8.4, CREAM)
    for t in [-1, 1]:
        face(
            [w.p(-11.6, 13.13, 4.3 * t), w.p(11.6, 13.13, 4.3 * t), w.p(8.1, 14.89, 0), w.p(-8.1, 14.89, 0)],
            "slate",
        )
        face([w.p(11.6 * t, 13.13, -4.3), w.p(11.6 * t, 13.13, 4.3), w.p(8.1 * t, 14.89, 0)], "slate")
        if not LOW:
            for x in range(-8, 9):
                w.rod((x, 13.16, 4.3 * t), (x, 14.91, 0), 0.036, SLATE, 4)
        end = Wall(-52, t * 11, 0 if t > 0 else pi)
        end.box(0, 11.58, 0.06, 5.26, 1.98, 0.14, INK)
        for x in [-1.68, 0, 1.68]:
            end.panel(x, 11.58, 0.15, 1.53, 1.82, "glass")
    w.box(0, 14.9, 0, 16.3, 0.16, 0.27, SLATE)
    # Field house behind the south end of the home stand.
    for i in range(4):
        w = Wall(-52, 72, i * pi / 2)
        d = 4 if i % 2 == 0 else 5
        masonry(w, 0, d, 18 - d * 2, 3.3, "brick")
        for x in [-2.71, 2.71]:
            w.box(x, 2.19, d + 0.08, 1.73, 0.89, 0.2, IRON)
            w.panel(x, 2.19, d + 0.19, 1.54, 0.72, "glass")
            w.box(x, 1.72, d + 0.13, 1.91, 0.13, 0.31, SAND)
        if i == 2:
            w.box(0, 1.3, d + 0.09, 1.73, 2.6, 0.2, INK)
            w.box(0, 1.23, d + 0.21, 1.53, 2.46, 0.06, RED)
            w.box(-0.49, 1.11, d + 0.26, 0.33, 0.06, 0.08, GOLD)
            w.panel(0, 1.9, d + 0.26, 0.54, 0.54, "crest")
    world.box(-52, 3.36, 72, 10.56, 0.23, 8.56, SAND)
    world.box(-52, 3.51, 72, 10.66, 0.11, 8.65, SLATE)


def grounds():
    slab(-60, 60, -68, -62, 0.022, "b4a791")

    slab(-4, 4, -62, -57, 0.022, "b4a791")
    slab(-58, -46, 64, 78, 0.022, "b4a791")
    for t in [-1, 1]:
        stripe(t * 56.5, 1, 7, 126, 0.022, "b4a791")
        stripe(t * 53.3, 1, 0.35, 126, 0.031, SAND)
        for j in range(-12, 13):
            x = t * 58.5
            span((x, 0, 6 * j), (x, 1.62, 6 * j), 0.061, IRON)
        for h in [1.57] if LOW else [0.47, 1.03, 1.57]:
            span((t * 58.5, h, -72), (t * 58.5, h, 72), 0.048, IRON)
    # A six metre clear opening on axis with the north portal.
    for a, b in [
        ((-26.5, -60), (-3, -60)),
        ((3, -60), (26.5, -60)),
        ((-26.5, 60), (26.5, 60)),
        ((26.5, -60), (26.5, 60)),
        ((-26.5, -60), (-26.5, 60)),
    ]:
        w, width = between((a[0], 0, a[1]), (b[0], 0, b[1]))
        w.box(0, 1.545, 0, width, 0.083, 0.08, IRON)
        count = ceil(width / (6 if LOW else 3))
        for i in range(count + 1):
            u = width * (i / count - 0.5)
            w.rod((u, 0, 0), (u, 1.62, 0), 0.054, SLATE, 4)
            if i and not LOW:
                w.panel(u - width / count / 2, 0.775, 0, width / count, 1.48, "wire")


def geometry(low):
    global LOW
    LOW = low
    for values in [P, UV, I, C]:
        values.clear()
    gate()
    field()
    board()
    poles()
    stand(-1)
    stand(1)
    buildings()
    grounds()
    pos = np.array(P, "<f4")
    idx = np.array(I, "<u4" if len(P) > 65535 else "<u2").reshape(-1, 3)
    uv = np.array(UV, "<f4")
    tri = pos[idx]
    e, f = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    normal = np.cross(e, f)
    length = np.linalg.norm(normal, axis=1)
    assert length.min() > 1.0e-8, tri[length.argmin()]
    normal /= length[:, None]
    duv = uv[idx[:, 1]] - uv[idx[:, 0]]
    dvv = uv[idx[:, 2]] - uv[idx[:, 0]]
    sign = np.sign(duv[:, 0] * dvv[:, 1] - dvv[:, 0] * duv[:, 1])
    assert np.all(sign)
    tan = (e * dvv[:, 1, None] - f * duv[:, 1, None]) * sign[:, None]
    tan /= np.linalg.norm(tan, axis=1, keepdims=True)
    n, t = np.empty_like(pos), np.empty((len(P), 4), "<f4")
    for j in range(3):
        n[idx[:, j]] = normal
        t[idx[:, j], :3] = tan
        t[idx[:, j], 3] = sign
    assert np.isfinite(t).all()
    return {
        "POSITION": pos,
        "NORMAL": n,
        "TEXCOORD_0": uv,
        "TANGENT": t,
        "COLOR_0": np.array(C, "u1"),
        "indices": idx.reshape(-1),
    }


def primitive(doc):
    (mesh,) = [m for m in doc["meshes"] if not m["name"].endswith("-colonly")]
    return mesh["primitives"][0]


def fingerprint(doc, buf):
    digest = hashlib.sha256()
    views = blocks(doc, buf)
    for mesh in doc["meshes"]:
        if mesh["name"].endswith("-colonly"):
            for p in mesh["primitives"]:
                for i in [*p["attributes"].values(), p["indices"]]:
                    digest.update(views[doc["accessors"][i]["bufferView"]])
    for key in ("nodes", "materials", "images", "textures", "samplers", "scenes"):
        digest.update(json.dumps(doc.get(key), sort_keys=True).encode())
    return digest.hexdigest()


def encode(source, arrays):
    doc, buf = read_glb(source)
    views = blocks(doc, buf)
    pr = primitive(doc)
    attrs = pr["attributes"]
    acc = doc["accessors"]
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(acc)
        acc.append({"bufferView": len(views), "componentType": 5121, "normalized": True, "type": "VEC4"})
        doc["bufferViews"].append({"buffer": 0, "target": 34962})
        views.append(b"")
    for key, arr in arrays.items():
        slot = acc[attrs[key] if key != "indices" else pr["indices"]]
        if key == "POSITION":
            for k, v in [("min", arr.min(axis=0)), ("max", arr.max(axis=0))]:
                assert np.array_equal(v, slot[k]), (k, v, slot[k])
        slot["count"] = len(arr)
        if key == "indices":
            slot["componentType"] = 5125 if arr.itemsize == 4 else 5123
        views[slot["bufferView"]] = arr.tobytes()
    data = bytearray()
    for view, b in zip(doc["bufferViews"], views, strict=True):
        view["byteOffset"] = len(data)
        view["byteLength"] = len(b)
        data.extend(b)
        data.extend(bytes(-len(data) % 4))
    doc["buffers"][0]["byteLength"] = len(data)
    doc["asset"]["generator"] = "Sunday Rides / build_sunday_sirrine.py"
    raw = json.dumps(doc, separators=(",", ":")).encode()
    raw += b" " * (-len(raw) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(raw) + len(data), len(raw), b"JSON")
        + raw
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def check(source, dest):
    counts = []
    for low in [False, True]:
        filename = NAME + ("_lod1" if low else "") + ".glb"
        doc, buf = read_glb(dest / filename)
        digest = fingerprint(doc, buf)
        assert (
            digest
            == fingerprint(*read_glb(source / filename))
            == (
                "86af243a248f8a0137392d91ef9b6457400ba6415782c077a91848951b8129f7"
                if low
                else "4a6d053a74ce73ea9ee708921df439315d5b6199a32ea0a6f7fb9edf5ab3c008"
            )
        )
        report = validate((dest / filename).resolve())
        print(filename, digest, report["triangles"], report["sha256"])
        counts.append(report["triangles"])
        attrs = primitive(doc)["attributes"]
        pos = np.asarray(accessor(doc, buf, attrs["POSITION"]))
        assert np.array_equal(pos.min(axis=0), [-60, 0, -88])
        assert np.array_equal(pos.max(axis=0), [60, 25.690000534057617, 78])
        uv = np.asarray(accessor(doc, buf, attrs["TEXCOORD_0"]))
        lit = pos[((uv > 0.5) & (uv < 0.75)).all(axis=1)]
        assert len(lit) > 0 and lit[:, 1].min() > 23
        assert len(set(map(tuple, np.sign(lit[:, [0, 2]])))) == 4
        assert 0 < uv.min() and uv.max() < 1
        for key in ["NORMAL", "TANGENT"]:
            directions = np.asarray(accessor(doc, buf, attrs[key]))[:, :3]
            assert np.allclose(np.linalg.norm(directions, axis=1), 1.0, atol=0.0001)
        for x in [-5.4, 0, 5.4]:
            corridor = (abs(pos[:, 0] - x) < 1.5) & (abs(pos[:, 2] + 82) < 1.5)
            assert not np.any(corridor & (pos[:, 1] > 0.1) & (pos[:, 1] < 2.3))
    assert counts[1] < 0.6 * counts[0] and counts[0] < 55000 and counts[1] < 16600
    for m in MAPS:
        with Image.open(dest / f"{NAME}_{m}.png") as im:
            assert im.size == (4096, 4096)
            if m in ("albedo", "emissive"):
                values = np.asarray(im)
                for i in range(16):
                    y, x = divmod(i, 4)
                    cell = values[y * 1024 : y * 1024 + 1024, x * 1024 : x * 1024 + 1024]
                    if m == "albedo":
                        assert cell[:, :, 3].min() == (0 if i == 6 else 255)
                    else:
                        assert (cell.max() > 0) == (i == 10)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--out", type=Path)
    group.add_argument("--check", type=Path)
    args = parser.parse_args()
    if args.out:
        assert args.source.resolve() != args.out.resolve()
        args.out.mkdir(parents=True, exist_ok=True)
        images = atlas()
        for low in [False, True]:
            filename = NAME + ("_lod1" if low else "") + ".glb"
            temp = args.out / (filename + ".tmp")
            temp.write_bytes(encode(args.source / filename, geometry(low)))
            temp.replace(args.out / filename)
        for m, im in zip(MAPS, images, strict=True):
            temp = args.out / f"{NAME}_{m}.tmp"
            im.resize((4096, 4096), Image.Resampling.NEAREST).save(temp, format="PNG")
            temp.replace(temp.with_suffix(".png"))
    check(args.source, args.out or args.check)
