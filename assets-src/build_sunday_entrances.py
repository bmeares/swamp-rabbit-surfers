"""Rebuild the Sunday Rides park gates and neighborhood monuments.

python -B assets-src/build_sunday_entrances.py [path/to/assets/v2/props]

Run after a legacy export or on the shipped models. The original name plates,
materials, markers and collision are the templates. No atlas JSON is written.
Uses Pillow and the Sunday Rides street furniture helpers (NumPy, fontTools, Shapely 2.1+).
Metres, +Y up, -Z towards the road.
"""

import argparse
import json
import struct
from functools import cache
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from build_market_days import Model, Y, Z, rgb
from build_sunday_stops import surface
from build_trail_furniture import PROPS, SIDES
from validate_assets import read_glb

FONTS = PROPS.parents[2] / "ui/fonts"
PARKS = "park_names_atlas"
COUNTY = "park_names_county_atlas"
NEIGHBORHOODS = "neighborhood_names_atlas"
PRINTS = (PARKS, COUNTY, NEIGHBORHOODS)
CREAM, SUN, UNDER = "#fff9df", "#ffcb67", "#092726"

# Keep compound names and qualifiers together, including punctuation. The
# longest title needs three lines at the game's 128 x 64 effective resolution.
BREAKS = {
    name.replace("|", " "): name.split("|")
    for name in (
        "Paris Mountain|State Park",
        "Lake Conestee|Nature Park",
        "Lake Conestee|Nature Park|(North Area)",
        "Riverbend|Equestrian Park",
        "Westside Park|and Aquatic Center",
        "Wenwood|Soccer Complex",
        "Pavilion|Recreation Complex",
        "Chico Bolin|Athletic Complex|at Trailblazer Park",
        "Brushy Creek|Soccer Complex",
        "Mauldin Cultural|and Sports Center",
        "Staunton Bridge|Community Center",
        "Piney Mountain|Park",
        "Shoeless Joe|Jackson|Memorial Park",
        "Cancer|Survivors Park",
        "Sterling|Athletic Field",
        "North Main|Rotary Park",
        "West Greenville|Community|Center Park",
        "Freetown|Community Center",
        "Phillis Wheatley|Community Center",
        "Sterling|Community Center",
        "Brutontown|Community Center",
        "David Hellams|Community|Center Park",
        "Nicholtown|Community|Center Park",
        "Viola / Thompson|Gardner Park",
        "Juanita Butler|Community|Center Park",
        "McDaniel Green|Garden|@ Cleveland Park",
        "Green Avenue|Memorial Park",
        "Hessie T.|Morrah Park",
        "Otter Creek|Waterpark",
        "Rock Quarry|Garden|@ Cleveland Park",
        "Berea|Community Center",
        "Sliding Rock|Creek Park",
        "Sue Simpson|Garden Park",
        "East North|Street Park",
        "Railroad|Mini-Park",
        "Henry Bacon|McKoy Park",
        "Bobby Pearse|Center",
        "Park Avenue|Gym",
        "Shaw (Rose)|Garden Park",
        "Pedricks Garden|@ Falls Park",
        "Ella Mae|Logan Park",
        "Sears Shelter|and Log Cabin",
    )
}


@cache
def font(serif):
    name = "fraunces/Fraunces.ttf" if serif else "sourcesans3/SourceSans3.ttf"
    face = ImageFont.truetype(FONTS / name, 192, layout_engine=ImageFont.Layout.BASIC)
    face.set_variation_by_axes([23, 700, 84, 1] if serif else [752])
    return face


def lettering(tile, text, x, y, width, height, *, serif=True, color=CREAM, spacing=0, squeeze=0.84):
    """Set a single line from the actual glyph bounds, allowing for descenders."""
    face = font(serif)
    mask = Image.new("L", (round(face.getlength(text) + len(text) * spacing) + 48, 288))
    d = ImageDraw.Draw(mask)
    if spacing:
        offset = 24
        for ch in text:
            d.text((offset, 212), ch, 255, font=face, anchor="ls")
            offset += face.getlength(ch) + spacing
    else:
        d.text((24, 212), text, 255, font=face, anchor="ls")
    mask = mask.crop(mask.getbbox())
    scale = min(height / mask.height, width / mask.width / squeeze)
    w = min(width, round(mask.width * scale))
    h = round(mask.height * scale)
    mask = mask.resize((w, h), Image.Resampling.LANCZOS)
    left, top = x - w // 2, y - h // 2
    tile.paste(UNDER, (left, top + max(2, h // 16)), mask)
    tile.paste(color, (left, top), mask)
    return w


def field(width, top, foot):
    a, b = [list(bytes.fromhex(c)) for c in (top, foot)]
    paint = np.linspace(a, b, 256).round().astype("u1")
    return Image.fromarray(np.repeat(paint[:, None, :], width, axis=1))


def pine(d, x, y, h, c):
    for k in range(3):
        w = h * (0.18 + 0.047 * k)
        yp = y - (0.72 - 0.36 * k) * h
        d.polygon([(x - w, yp), (x + w, yp), (x, yp - h * 0.42)], c)


def bridge(d, x, y, w, h, line):
    """The two leaning pylons and one side of cables over the Reedy."""
    for s in SIDES:
        d.line([(x + s * w * 0.48, y), (x + s * w * 0.27, y - h)], CREAM, line)
        d.line(
            [(x + s * w * 0.27, y - h * 1.1), (x + s * w * 0.27 + h * 0.14, y + h * 0.13)],
            CREAM,
            line + 2,
        )
    d.line(
        [(x + t * w * 0.27, y - h * (0.20 + 0.8 * t * t)) for t in np.linspace(-1, 1, 19)],
        CREAM,
        line,
    )
    d.line([(x - w * 0.5, y), (x + w * 0.5, y)], CREAM, line + 1)


def park_landscape(d, county):
    # A strip of the Blue Ridge or the Reedy, under the lettering.
    d.ellipse((222, 210, 287, 266), "#ffac4b")
    d.polygon(
        [
            (0, 254),
            (0, 210),
            (72, 203),
            (142, 218),
            (184, 209),
            (293, 236),
            (391, 201),
            (418, 206),
            (485, 202),
            (512, 208),
            (512, 254),
        ],
        "#28846f",
    )
    d.polygon(
        [
            (0, 255),
            (0, 227),
            (104, 208),
            (220, 241),
            (357, 219),
            (421, 229),
            (497, 209),
            (512, 214),
            (512, 255),
        ],
        "#73b68a",
    )
    if county:
        for s in SIDES:
            for x, h, c in [(193, 47, "#a7d28e"), (164, 28, "#1a604e"), (211, 45, "#164736")]:
                pine(d, 256 + s * x, 249, h, c)
        d.polygon(
            [(209, 255), (277, 235), (246, 227), (266, 220), (258, 227), (304, 235), (241, 255)],
            SUN,
        )
    else:
        d.polygon([(100, 255), (206, 233), (316, 227), (430, 255)], "#73c4c2")
        bridge(d, 256, 237, 197, 31, 5)
        for x0, x1, y in [(196, 236, 246), (231, 278, 251), (264, 305, 247)]:
            d.line((x0, y, x1, y), CREAM, 4)
        for s in SIDES:
            for dx, dy, r in [(217, 221, 23), (185, 228, 17), (238, 220, 14)]:
                x = 256 + s * dx
                d.ellipse((x - r, dy - r, x + r, dy + r), "#155544")


def park_tile(cell, county):
    tile = field(512, "153f40", "092d36") if county else field(512, "11523f", "08372f")
    d = ImageDraw.Draw(tile)
    park_landscape(d, county)
    maker = "GREENVILLE COUNTY" if county else "CITY OF GREENVILLE"
    if cell["owner"] in ("state", "other"):
        maker = "SOUTH CAROLINA"
    span = lettering(tile, maker, 256, 28, 364, 26, serif=False, spacing=12, color=SUN)
    for s in SIDES:
        d.line((256 + s * (span // 2 + 16), 28, 256 + s * 228, 28), SUN, 5)
    label = cell["label"]
    lines = BREAKS.get(label, label.rsplit(" ", 1))
    if len(lines) == 2 and lines[1] == "Park":
        lettering(tile, lines[0], 256, 96, 462, 76)
        lettering(tile, "PARK", 256, 171, 178, 39, serif=False, spacing=33, color=CREAM)
        for s in SIDES:
            x = 256 + 109 * s
            d.polygon([(x, 170), (x + 27 * s, 162), (x + 65 * s, 170), (x + 27 * s, 178)], SUN)
    elif len(lines) == 2:
        for s, text in zip(SIDES, lines):
            lettering(tile, text, 256, 122 + 38 * s, 464, 62, serif=max(map(len, lines)) <= 12)
    else:
        for i, text in enumerate(lines):
            lettering(tile, text, 256, 72 + 50 * i, 460, 40, serif=False)
    return tile


# Scenes from the architecture, trees and local landmarks in profiles.json.
# They are illustrations on the entrance plaques, not municipal seals.
VIGNETTES = {
    "mill": {
        "DUNEAN",
        "JUDSON",
        "WOODSIDE",
        "BRANDON",
        "POE MILL",
        "MONAGHAN",
        "MILLS MILL",
        "AMERICAN SPINNING",
        "WEST GREENVILLE",
        "VILLAGE OF WEST GREENVILLE",
    },
    "ridge": {
        "TRAVELERS REST",
        "PARIS MOUNTAIN",
        "BEREA",
        "WELCOME",
        "BOTANY WOODS",
        "MONTEBELLO",
        "GREEN VALLEY",
        "CHANTICLEER",
    },
    "porch": {
        "HAMPTON-PINCKNEY",
        "NORTH MAIN",
        "EARLE STREET",
        "PETTIGRU",
        "OVERBROOK",
        "HAYNIE-SIRRINE",
        "ALTA VISTA",
        "BRUTONTOWN",
        "NICHOLTOWN",
        "GREATER SULLIVAN",
    },
    "river": {"DOWNTOWN", "WEST END", "SOUTHERNSIDE", "SANS SOUCI"},
    "bell": {"FURMAN"},
    "bloom": {"PARK AVENUE", "VERDAE", "HOLLINGSWORTH PARK", "CHERRYDALE", "AUGUSTA ROAD"},
}
JADE = "#55b394"
INK = "#113a39"
MINT = "#a9d687"
CLAY = "#e47a45"


def crest(d, scene):
    # A little arched window with a brass lip and green sill.
    d.rounded_rectangle((31, 33, 221, 218), radius=88, fill=SUN)
    d.rectangle((31, 113, 221, 218), fill=SUN)
    d.rounded_rectangle((39, 41, 213, 205), radius=80, fill="#116564")
    d.rectangle((39, 115, 213, 208), fill="#116564")
    d.ellipse((105, 60, 179, 134), "#ffb94e")
    if scene == "bloom":
        d.ellipse((58, 86, 191, 187), "#116564")
        for s in SIDES:
            for t in SIDES:
                d.polygon(
                    [
                        (126, 122),
                        (126 + 50 * s, 119 + 16 * t),
                        (126 + 63 * s, 123 + 52 * t),
                        (126 + 24 * s, 120 + 45 * t),
                    ],
                    MINT,
                )
            for x, y in [(126 + 42 * s, 124), (126, 124 + 42 * s)]:
                d.ellipse((x - 29, y - 29, x + 29, y + 29), CREAM)
        d.ellipse((94, 92, 158, 156), CREAM)
        d.ellipse((105, 103, 147, 145), "#efa235")
        for x, y in [(118, 120), (134, 120), (126, 134)]:
            d.ellipse((x - 4, y - 4, x + 4, y + 4), INK)
    elif scene == "oak":
        for x, y, r, c in [
            (85, 110, 34, "#84c77a"),
            (118, 85, 38, MINT),
            (159, 103, 37, "#80c86e"),
            (116, 115, 38, "#5bab65"),
            (174, 124, 24, JADE),
        ]:
            d.ellipse((x - r, y - r, x + r, y + r), c)
        d.polygon([(98, 188), (116, 163), (122, 88), (132, 120), (138, 166), (155, 188)], INK)
        for s in SIDES:
            d.line([(126, 150), (126 + s * 39, 109)], INK, 10)
        d.polygon([(39, 184), (124, 166), (213, 189), (213, 208), (39, 208)], "#85ba63")
    else:
        d.polygon(
            [(39, 145), (80, 102), (111, 120), (164, 83), (213, 127), (213, 208), (39, 208)], JADE
        )
        d.polygon([(39, 163), (106, 130), (163, 148), (213, 128), (213, 208), (39, 208)], "#228670")
        if scene == "mill":
            d.rectangle((77, 76, 96, 165), CLAY)
            d.rectangle((72, 73, 101, 80), CREAM)
            d.polygon(
                [
                    (52, 140),
                    (107, 113),
                    (107, 140),
                    (163, 113),
                    (163, 136),
                    (200, 136),
                    (200, 184),
                    (52, 184),
                ],
                "#ba5733",
            )
            d.line(
                [(52, 140), (107, 113), (107, 140), (163, 113), (163, 136), (200, 136)],
                CREAM,
                7,
                joint="curve",
            )
            for x in range(63, 190, 27):
                d.rectangle((x, 150, x + 13, 173), SUN)
        elif scene == "porch":
            d.polygon([(67, 128), (126, 79), (185, 128), (185, 185), (67, 185)], CLAY)
            d.line([(58, 134), (126, 78), (194, 134)], CREAM, 11, joint="curve")
            d.ellipse((116, 103, 136, 123), INK)
            d.rectangle((112, 146, 140, 185), INK)
            d.rectangle((62, 132, 190, 141), CREAM)
            for x in [72, 95, 149, 172]:
                d.rectangle((x, 141, x + 8, 183), CREAM)
        elif scene == "bell":
            d.polygon([(95, 104), (126, 47), (157, 104)], INK)
            d.rectangle((103, 102, 149, 181), CREAM)
            d.rectangle((117, 116, 135, 140), INK)
            d.rectangle((99, 146, 153, 157), "#eba149")
            d.rectangle((97, 103, 155, 110), SUN)
        elif scene == "river":
            bridge(d, 126, 161, 154, 61, 7)
            d.rectangle((39, 171, 213, 208), "#49aea7")
        else:
            for x, h, c in [(81, 80, MINT), (174, 118, INK), (141, 78, "#105848")]:
                pine(d, x, 189, h, c)
            d.polygon(
                [
                    (109, 208),
                    (132, 176),
                    (101, 158),
                    (134, 148),
                    (115, 160),
                    (159, 177),
                    (135, 208),
                ],
                SUN,
            )
    if scene in ("river", "bell"):
        d.rectangle((39, 181, 213, 208), "#49aea7")
        d.line((64, 186, 132, 186), CREAM, 6)
        d.line((130, 199, 173, 199), SUN, 6)
    elif scene != "ridge":
        d.polygon([(39, 181), (128, 190), (213, 177), (213, 208), (39, 208)], INK)


def neighborhood_tile(cell):
    key = cell["profile_key"]
    scene = next((s for s, keys in VIGNETTES.items() if key in keys), "oak")
    if scene == "mill":
        tile = field(1024, "633437", "3a222a")
    elif scene in ("river", "bell"):
        tile = field(1024, "20495a", "112e42")
    else:
        tile = field(1024, "16493e", "092e2b")
    d = ImageDraw.Draw(tile)
    crest(d, scene)
    label = cell["label"]
    for y in (22, 234):
        d.line((244, y, 993, y), SUN, 5)
    if label.startswith("Village of "):
        lettering(tile, "VILLAGE OF", 619, 72, 366, 43, serif=False, color=SUN, spacing=22)
        lettering(tile, label[11:], 619, 157, 754, 99)
    elif label == "Greenline-Spartanburg":
        for y, text in [(78, "Greenline-"), (179, "Spartanburg")]:
            lettering(tile, text, 619, y, 754, 89)
    else:
        lettering(tile, label, 619, 127, 754, 141)
    return tile


def atlas(directory, stem):
    catalog = PARKS if stem == COUNTY else stem
    spec = json.loads((directory / f"{catalog}.json").read_text())
    columns, rows = spec["grid"]
    atlas = Image.new("RGB", spec["size_px"], UNDER)
    w, h = atlas.width // columns, atlas.height // rows
    for cell in spec["cells"]:
        tile = neighborhood_tile(cell) if stem == NEIGHBORHOODS else park_tile(cell, stem == COUNTY)
        assert tile.size == (w, h)
        i = cell["id"]
        atlas.paste(tile, (i % columns * w, i // columns * h))
    return atlas


# Cast enamel, brass, oiled cypress and local red brick. All colour and
# contact shade share the existing opaque surface with its PBR atlas.
IRON, FIR, TEAL, GREEN = "223938", "12413d", "226459", "338777"
BRASS, HONEY, SHELL = "f7a83d", "ffd164", "fff2cf"
CYPRESS, BARK, TOAST = "bc6939", "743728", "e99349"
STONE, BUFF, SHADE = "eed3a0", "ce9664", "854f37"
BRICK, IVORY = 1, 7


def band(m, start, end, paint, cell=IVORY):
    """Join successive courses. The points go round the post or lintel."""
    for j in range(len(start)):
        a, b, c, d = start[j - 1], start[j], end[j], end[j - 1]
        n = np.cross(d - a, b - a)
        n /= np.linalg.norm(n)
        m.face([a, b, c, d], rgb(paint) * (1 + 0.13 * n[1]), n, cell)


def pillar(m, x, z, levels, cell=IVORY):
    # Half extents let the shoulders, collar and finial flare independently.
    def course(y, w, d, paint):
        return np.array(
            [(x + u * w, y, z + v * d) for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
        )

    base = course(*levels[0])
    for level in levels[1:]:
        cap = course(*level)
        band(m, base, cap, level[3], cell)
        base = cap
    if cell == IVORY:
        m.face(base, levels[-1][3], Y)


def plate(m, contour, z, c, front=False):
    m.face([(x, y, z) for x, y in contour], c, -Z if front else Z)


def nail(m, x, y, z, r, front=False):
    a = np.arange(6) * np.pi / 3
    ring = [(x + r * np.cos(t), y + r * np.sin(t)) for t in a]
    plate(m, ring, z, [rgb(HONEY if t < np.pi else BRASS) for t in a], front)


def post(m, side, county):
    x = side * 1.2
    shaft = CYPRESS if county else TEAL
    tip = CYPRESS if county else HONEY
    pillar(
        m,
        x,
        0,
        [
            (0, 0.079, 0.079, None),
            (0.20, 0.079, 0.079, IRON),
            (0.23, 0.08, 0.08, BRASS),
            (0.265, 0.061, 0.061, FIR),
            (2.295, 0.061, 0.061, shaft),
            (2.33, 0.075, 0.075, BRASS),
            (2.38, 0.075, 0.075, FIR),
            (2.40, 0.08, 0.08, HONEY),
            (2.48, 0.014 if not county else 0.036, 0.024, tip),
        ],
    )
    for y in (1.053, 2.136):
        # The ribs on the posts die into the saddle brackets.
        if county:
            pillar(m, x, 0, [(y - 0.049, 0.071, 0.067, None), (y + 0.049, 0.071, 0.067, IRON)])
        else:
            plate(
                m,
                [
                    (x - 0.062, y - 0.047),
                    (x + 0.062, y - 0.047),
                    (x + 0.062, y + 0.047),
                    (x - 0.062, y + 0.047),
                ],
                -0.067,
                FIR,
                True,
            )
        nail(m, x, y, -0.071, 0.029, True)
    for s in SIDES:
        # Raised flute or tapered grain, visible from both approaches.
        z = 0.063 * s
        plate(
            m,
            [(x - 0.039, 0.31), (x - 0.023, 0.49), (x - 0.017, 2.285), (x - 0.038, 2.245)],
            z,
            TOAST if county else GREEN,
            s < 0,
        )
        plate(
            m,
            [(x + 0.022, 0.32), (x + 0.036, 0.294), (x + 0.035, 2.23)],
            z,
            BARK if county else FIR,
            s < 0,
        )
        nail(m, x, 0.128, 0.08 * s, 0.022, s < 0)


def panel(m, county):
    def profile(inset):
        w = 1.152 - inset
        outline = [(-w + 0.057, 0.959 + inset), (w - 0.057, 0.959 + inset), (w, 1.016 + inset)]
        if county:
            outline.extend([(w, 2.212 - inset), (0, 2.374 - inset), (-w, 2.212 - inset)])
        else:
            outline.extend(
                [(w * t, 2.225 + 0.157 * (1 - t * t) - inset) for t in np.linspace(1, -1, 9)]
            )
        return outline + [(-w, 1.016 + inset)]

    border = TOAST if county else BRASS
    back, front = [np.array([(x, y, z) for x, y in profile(0)]) for z in (0.043, -0.063)]
    band(m, back, front, BARK if county else FIR)
    m.face(front, border, -Z)
    m.face(back, border, Z)
    for side in SIDES:
        plate(m, profile(0.025), -0.065 if side < 0 else 0.046, FIR if county else TEAL, side < 0)
    if county:
        # Peak of the fascia follows the cut of a pair of rafters.
        for x in SIDES:
            plate(
                m, [(x * 0.151, 2.298), (x * 0.756, 2.213), (x * 0.135, 2.242)], -0.069, TOAST, True
            )
        plate(m, [(0, 2.195), (-0.104, 2.253), (0, 2.316), (0.104, 2.253)], -0.071, HONEY, True)
    else:
        # A spray of gilt leaves in the curved ironwork.
        for x in SIDES:
            m.leaf((0, 2.199, -0.069), (0.178 * x, 2.294, -0.069), 0.028, HONEY, -Z)
            plate(
                m, [(x * 0.251, 2.255), (x * 0.806, 2.209), (x * 0.264, 2.229)], -0.069, BRASS, True
            )
        m.leaf((0, 2.207, -0.068), (0, 2.339, -0.068), 0.031, SHELL, -Z)


def relief(m, county):
    """A painted landscape between the two bolted battens on the park side."""
    for y in [1.065, 2.119]:
        m.box((0, y, 0.059), (2.416, 0.078, 0.032), CYPRESS if county else FIR)
        for x in SIDES:
            nail(m, 1.035 * x, y, 0.079, 0.025)
    x = 0.178 if county else -0.172
    a = np.arange(16) * np.pi / 8
    plate(m, [(x + 0.222 * np.cos(t), 1.788 + 0.222 * np.sin(t)) for t in a], 0.049, "ffad43")
    for px, y, l in [(-0.669, 1.896, 0.214), (-0.587, 1.945, 0.15), (0.71, 1.842, 0.187)]:
        plate(
            m,
            [(px - l / 2, y), (px + l / 2, y), (px + l / 2, y + 0.022), (px - l / 2, y + 0.022)],
            0.05,
            HONEY,
        )
    for k, (paint, heights) in enumerate(
        [
            ("419982", [1.61, 1.782, 1.607, 1.741, 1.542, 1.801, 1.651, 1.703, 1.648]),
            ("76b17b", [1.44, 1.59, 1.511, 1.34, 1.45, 1.427, 1.55, 1.627, 1.472]),
        ]
    ):
        xx = np.linspace(-1.112, 1.112, len(heights))
        for i in range(1, len(xx)):
            plate(
                m,
                [
                    (xx[i - 1], 1.104),
                    (xx[i], 1.104),
                    (xx[i], heights[i]),
                    (xx[i - 1], heights[i - 1]),
                ],
                0.052 + 0.003 * k,
                paint,
            )
    if county:
        for s in SIDES:
            for x, h, paint in [
                (0.846, 0.851, FIR),
                (0.594, 0.564, "a7d17d"),
                (0.996, 0.526, "235c46"),
            ]:
                for j in range(3):
                    w = h * (0.22 - 0.04 * j)
                    y = 1.117 + h * 0.24 * j
                    plate(
                        m,
                        [(x * s - w, y), (x * s, y + 0.52 * h), (x * s + w, y)],
                        0.059 + 0.001 * j + 0.002 * x,
                        paint,
                    )
        route = [
            (-0.141, 1.104, 0.103),
            (0.119, 1.259, 0.071),
            (-0.122, 1.371, 0.033),
            (0.14, 1.512, 0.01),
        ]
        for (x, y, r), (u, v, h) in zip(route, route[1:]):
            plate(m, [(x - r, y), (x + r, y), (u + h, v), (u - h, v)], 0.059, HONEY)
    else:
        # Liberty Bridge. A single curved cable with two leaning masts.
        plate(m, [(-0.87, 1.104), (0.638, 1.104), (0.253, 1.467), (-0.281, 1.467)], 0.058, "49b3b3")
        for s in SIDES:
            x = 0.437 * s
            plate(
                m,
                [(x, 1.363), (x + 0.052, 1.363), (x - 0.032, 1.984), (x - 0.078, 1.984)],
                0.062,
                SHELL,
            )
            plate(
                m,
                [(x - 0.057, 1.95), (x - 0.053, 1.912), (0.94 * s, 1.459), (0.94 * s, 1.492)],
                0.063,
                SHELL,
            )
        t = np.linspace(-1, 1, 9)
        x = t * 0.44 - 0.055
        y = 1.584 + 0.351 * t * t
        for i in range(1, len(t)):
            plate(
                m,
                [
                    (x[i - 1], y[i - 1]),
                    (x[i], y[i]),
                    (x[i], y[i] + 0.029),
                    (x[i - 1], y[i - 1] + 0.029),
                ],
                0.064,
                SHELL,
            )
        for i in range(1, len(t) - 1):
            plate(
                m,
                [(x[i], 1.47), (x[i] + 0.012, 1.47), (x[i] + 0.012, y[i]), (x[i], y[i])],
                0.063,
                SHELL,
            )
        plate(m, [(-0.97, 1.437), (0.97, 1.437), (0.97, 1.487), (-0.97, 1.487)], 0.066, SHELL)
        for x, y, l in [(-0.163, 1.334, 0.243), (0.11, 1.231, 0.245), (-0.266, 1.179, 0.146)]:
            plate(
                m,
                [(x - l / 2, y), (x + l / 2, y), (x + l / 2, y + 0.025), (x - l / 2, y + 0.025)],
                0.061,
                "a1f0de",
            )


def park(m, county):
    for x in SIDES:
        post(m, x, county)
    panel(m, county)
    relief(m, county)


def masonry(m):
    # Brick curtain between the two piers. The foot and coping land inside
    # the original overhangs, including the 3 cm bias towards the street.
    pillar(
        m,
        0,
        -0.03,
        [
            (0, 2.082, 0.515, None),
            (0.064, 2.082, 0.515, SHADE),
            (0.189, 2.082, 0.515, BUFF),
            (0.245, 2.028, 0.473, STONE),
        ],
    )
    for side in SIDES:
        x = side * 1.818
        pillar(
            m,
            x,
            -0.03,
            [
                (0.19, 0.247, 0.494, None),
                (0.278, 0.247, 0.494, BUFF),
                (0.314, 0.222, 0.468, STONE),
            ],
        )
        pillar(m, x, -0.03, [(0.189, 0.218, 0.464, None), (1.475, 0.218, 0.464, BRICK)], BRICK)
        pillar(
            m,
            x,
            -0.03,
            [
                (1.415, 0.219, 0.466, None),
                (1.461, 0.26, 0.497, SHADE),
                (1.49, 0.302, 0.54, BUFF),
                (1.571, 0.302, 0.54, STONE),
                (1.68, 0.167, 0.396, STONE),
            ],
        )
        # Glazed diamonds inlaid into each face of the gateposts.
        for s in SIDES:
            for r, z, c in [(0.15, 0.467, FIR), (0.098, 0.470, HONEY), (0.054, 0.473, TEAL)]:
                plate(
                    m,
                    [(x, 0.912 + r), (x + r, 0.912), (x, 0.912 - r), (x - r, 0.912)],
                    -0.03 + s * z,
                    c,
                    s < 0,
                )
        z = -0.03 + 0.331 * side
        m.face(
            [(-1.62, 0.22, z), (1.62, 0.22, z), (1.62, 1.39, z), (-1.62, 1.39, z)],
            SHELL,
            Z * side,
            BRICK,
        )
    # Broad, stepped limestone cap and drip edge above the bronze tablet.
    pillar(
        m,
        0,
        -0.03,
        [
            (1.336, 1.612, 0.359, None),
            (1.394, 1.612, 0.417, SHADE),
            (1.493, 1.612, 0.423, STONE),
            (1.523, 1.612, 0.386, STONE),
        ],
    )
    for s in SIDES:
        z = -0.03 + s * 0.425
        key = [(-0.129, 1.329), (0.129, 1.329), (0.193, 1.506), (-0.193, 1.506)]
        plate(m, key, z, BUFF, s < 0)
        for j in (1, 3):
            p, q = key[j - 1], key[j]
            m.face([(*p, z), (*q, z), (*q, z - s * 0.072), (*p, z - s * 0.072)], BUFF, Y * (j - 2))
        plate(
            m, [(0, 1.35), (0.078, 1.425), (0, 1.489), (-0.078, 1.425)], z + s * 0.003, FIR, s < 0
        )

    def frame(z, w, h):
        return np.array([(x * w, 0.91 + y * h, z) for x, y in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])

    ring = frame(-0.352, 1.606, 0.423)
    for z, w, h, c in [
        (-0.409, 1.606, 0.423, FIR),
        (-0.434, 1.605, 0.392, BRASS),
        (-0.445, 1.593, 0.369, HONEY),
    ]:
        lip = frame(z, w, h)
        band(m, ring, lip, c)
        ring = lip
    m.face(ring, FIR, -Z)
    m.box((0, 0.469, -0.416), (3.208, 0.067, 0.141), STONE)

    # A glazed dogwood tile and two soldier courses on the garden wall.
    for y in [0.371, 1.206]:
        plate(m, [(-1.602, y), (1.602, y), (1.602, y + 0.046), (-1.602, y + 0.046)], 0.305, BUFF)
    for w, z, c in [(0.388, 0.308, BUFF), (0.35, 0.312, FIR)]:
        plate(m, [(0, 0.8 - w), (w, 0.8), (0, 0.8 + w), (-w, 0.8)], z, c)
    for j in range(4):
        a = np.pi / 2 * j
        u = np.array([np.cos(a), np.sin(a)])
        v = np.array([-u[1], u[0]])
        points = [
            u * r + v * s + [0, 0.8]
            for r, s in [(0.01, 0), (0.13, -0.088), (0.235, -0.054), (0.235, 0.054), (0.13, 0.088)]
        ]
        plate(m, points, 0.317, SHELL)
    nail(m, 0, 0.8, 0.32, 0.065)


# Excludes the two triangles in the independently selected name plate.
LIMITS = {"park_sign": 420, "park_sign_county": 420, "neighborhood_sign": 284}


def brick_course(attributes):
    """Carry the existing mill-brick pattern around corners at one course height."""
    uv = attributes["TEXCOORD_0"]
    brick = uv[:, 1] < 0.25
    p = attributes["POSITION"][brick]
    t = np.cross(Y, attributes["NORMAL"][brick])
    # Centre the projection on each pier and align the bed joints on all walls.
    x = p.copy()
    x[np.abs(x[:, 2]) > 0.41, 0] -= np.sign(x[np.abs(x[:, 2]) > 0.41, 0]) * 1.818
    uv[brick] = np.column_stack((0.375 + 0.068 * (x * t).sum(1), 0.231 - 0.064 * p[:, 1]))
    attributes["TANGENT"][brick] = np.column_stack((t, -np.ones(len(t))))
    attributes["COLOR_0"][brick, :3] = np.where(
        p[:, 1, None] < 0.35, [187, 171, 166], [255, 247, 237]
    )


def build(path):
    name = path.stem
    model = Model()
    if name == "neighborhood_sign":
        masonry(model)
    else:
        park(model, name == "park_sign_county")
    assert len(model.tris) <= LIMITS[name], (name, len(model.tris))
    doc, old = read_glb(path)
    assert doc["meshes"][0]["name"] == name
    (prim,) = doc["meshes"][0]["primitives"]
    attrs = prim["attributes"]
    access, views = doc["accessors"], doc["bufferViews"]
    arrays, indices = surface(
        model, masonry if name == "neighborhood_sign" else park, access[attrs["POSITION"]]
    )
    if name == "neighborhood_sign":
        brick_course(arrays)
    # Weld only if all attributes, including contact shade, are identical.
    _, first, remap = np.unique(
        np.column_stack(list(arrays.values())), axis=0, return_index=True, return_inverse=True
    )
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(access)
        access.append(
            {"bufferView": len(views), "componentType": 5121, "normalized": True, "type": "VEC4"}
        )
        views.append({"buffer": 0, "target": 34962})
    changes = {attrs[k]: a[first] for k, a in arrays.items()}
    changes[prim["indices"]] = remap.ravel()[indices].astype("<u2")
    raw = bytearray()
    for i, view in enumerate(views):
        assert access[i]["bufferView"] == i and "byteStride" not in view
        if i in changes:
            array = changes[i]
            access[i]["count"] = len(array)
            blob = array.tobytes()
        else:
            offset = view.get("byteOffset", 0)
            blob = old[offset : offset + view["byteLength"]]
        view.update(byteOffset=len(raw), byteLength=len(blob))
        raw.extend(blob)
        raw.extend(bytes(-len(raw) % 4))
    doc["asset"]["generator"] = "Sunday Rides / Greenville entrances"
    doc["buffers"][0]["byteLength"] = len(raw)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(raw), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(raw), b"BIN\0")
        + raw
    )


def replace(path, data):
    if path.is_file() and path.read_bytes() == data:
        return
    with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    new = Path(tmp.name)
    new.chmod(0o644)
    new.replace(path)
    print(path.name, len(data), "bytes")


def main(directory):
    for key in LIMITS:
        path = directory / (key + ".glb")
        replace(path, build(path))
    for key in PRINTS:
        out = BytesIO()
        atlas(directory, key).save(out, format="PNG")
        replace(directory / (key + ".png"), out.getvalue())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=PROPS)
    main(parser.parse_args().directory)
