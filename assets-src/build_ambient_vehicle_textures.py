"""Draw the shared vehicle swatches. The original paint mask, ORM and lamp cells stay put."""

import io
import json
import math

import numpy as np
from PIL import Image, ImageDraw

from ambient_mesh import replace


def paint_atlas(folder):
    n = 512
    atlas = Image.new("RGB", (n * 4, n * 4))

    def cell(i, stops):
        # Y is continuous between paint stations, with padding for mips.
        y = np.clip((np.arange(n) / n - 0.06) / 0.88, 0, 1)
        at, colors = zip(*stops)
        rows = np.column_stack([np.interp(y, at, channel) for channel in zip(*colors)])
        tile = Image.fromarray(np.repeat(rows[:, None].astype("uint8"), n, axis=1))
        atlas.paste(tile, (i % 4 * n, i // 4 * n))
        return tile

    def solid(i, color):
        return cell(i, [(0, color)])

    cell(
        0,
        [
            (0, (206, 211, 216)),
            (0.16, (198, 203, 209)),
            (0.22, (209, 214, 218)),
            (0.39, (190, 196, 202)),
            (0.72, (176, 182, 190)),
            (0.95, (137, 146, 158)),
            (1, (111, 119, 128)),
        ],
    )
    # Two strips of doors, each with inset shadow and a bright return edge.
    draw = ImageDraw.Draw(atlas, "RGBA")
    for start, end, split in [(0.25, 0.47, False), (0.51, 0.99, True)]:
        x0, x1 = [round((0.06 + 0.88 * u) * n) for u in (start + 0.011, end - 0.011)]
        draw.rounded_rectangle((x0, 12, x1, 386), radius=12, outline=(35, 22, 18, 77), width=2)
        draw.rounded_rectangle((x0 + 2, 12, x1 - 2, 384), radius=11, outline=(254, 238, 219, 65), width=2)
        if split:
            x = (x0 + x1) // 2
            draw.line((x, 12, x, 385), (35, 22, 18, 77), 2)
            draw.line((x + 2, 12, x + 2, 385), (254, 238, 219, 65), 2)
    solid(1, (58, 63, 68))
    cell(2, [(0, (41, 37, 37)), (0.42, (67, 62, 62)), (0.76, (49, 45, 45)), (1, (38, 35, 36))])
    solid(3, (187, 189, 184))
    solid(4, (239, 234, 214))
    solid(5, (255, 238, 199))
    solid(6, (237, 167, 74))
    cell(7, [(0, (251, 208, 138)), (0.4, (255, 248, 219)), (1, (255, 219, 157))])

    # Embossed wheel cover with five teardrop vents, bright trim and a brass hub.
    cap = solid(8, (225, 214, 190))
    draw = ImageDraw.Draw(cap)
    for r, c in [(221, "#fff1d6"), (207, "#8e8278"), (198, "#b4aaaa"), (187, "#e6d9c0")]:
        draw.ellipse((256 - r, 256 - r, 256 + r, 256 + r), c)
    for i in range(5):
        a = i * math.tau / 5
        for d, c in [(6, "#fff4df"), (0, "#504c49"), (-6, "#34363b")]:
            draw.polygon(
                [
                    (256 + x * math.cos(a) - y * math.sin(a), 256 + d + x * math.sin(a) + y * math.cos(a))
                    for x, y in [
                        (77, -8),
                        (135, -53),
                        (151, -50),
                        (166, -16),
                        (164, 22),
                        (154, 48),
                        (138, 51),
                        (77, 10),
                    ]
                ],
                c,
            )
    for r, c in [(73, "#a39581"), (66, "#fff3df"), (54, "#b57233"), (43, "#f9c869")]:
        draw.ellipse((256 - r, 256 - r, 256 + r, 256 + r), c)
    atlas.paste(cap, (0, 2 * n))
    grille = cell(9, [(0, (36, 34, 36)), (0.7, (58, 56, 56)), (1, (38, 35, 36))])
    draw = ImageDraw.Draw(grille)
    for y in range(75, 480, 74):
        draw.rectangle((0, y, n, y + 15), "#756d64")
        draw.line((0, y, n, y), "#b6aa91", 5)
    atlas.paste(grille, (n, 2 * n))
    solid(10, (255, 164, 51))

    # Reflect a soft horizon and two narrow bands of sky in each pane.
    glass = cell(
        11,
        [
            (0, (77, 111, 127)),
            (0.13, (121, 163, 172)),
            (0.51, (95, 143, 157)),
            (0.59, (74, 116, 133)),
            (0.77, (55, 81, 100)),
            (0.95, (67, 95, 111)),
            (1, (45, 66, 82)),
        ],
    )
    draw = ImageDraw.Draw(glass, "RGBA")
    for x, w, a in [(179, 54, 35), (246, 14, 33), (401, 84, 18)]:
        draw.polygon([(x, 0), (x + w, 0), (x + w - 174, n), (x - 174, n)], (249, 251, 230, a))
    draw.polygon([(0, 276), (100, 298), (342, 255), (512, 227), (512, 512), (0, 512)], (38, 60, 76, 51))
    atlas.paste(glass, (3 * n, 2 * n))
    wood = solid(12, (123, 80, 57))
    # Put a small souvenir plate above the bed timber swatch. Its visual
    # rhythm stays legible after mipmapping to a few pixels.
    draw = ImageDraw.Draw(wood)
    draw.rectangle([0, 0, 512, 217], "#ffeac5")
    draw.polygon([(0, 143), (128, 177), (342, 140), (512, 178), (512, 217), (0, 217)], "#6daca6")
    draw.rectangle([0, 0, 512, 65], "#357574")
    draw.ellipse([205, 68, 298, 157], "#dc8743")
    for x in [82, 121, 167, 326, 365, 410]:
        draw.rounded_rectangle([x, 87, x + 21, 147], 4, "#4c4445")
    atlas.paste(wood, (0, 3 * n))
    cell(13, [(0, (149, 39, 26)), (0.4, (246, 71, 49)), (1, (178, 28, 19))])
    # Original little Blue Ridge sunrise for the delivery van.
    hills = solid(14, (250, 226, 183))
    draw = ImageDraw.Draw(hills)
    draw.ellipse((291, 90, 392, 286), "#e58a47")
    for x, y in [(135, 153), (216, 100)]:
        draw.line([(x - 13, y - 9), (x, y + 4), (x + 13, y - 9)], "#9b6742", 6)
    for ridge, c in [
        ([(0, 300), (140, 219), (185, 251), (251, 147), (386, 320), (512, 210)], "#79ada6"),
        ([(0, 210), (125, 321), (210, 276), (360, 358), (512, 226)], "#498180"),
        ([(0, 370), (115, 341), (205, 393), (347, 315), (422, 333), (512, 282)], "#385764"),
    ]:
        draw.polygon([*ridge, (512, 512), (0, 512)], c)
    atlas.paste(hills, (2 * n, 3 * n))
    solid(15, (36, 32, 34))
    # Preserve the shared material masks, including the amber side lights.
    emission = Image.new("RGB", atlas.size)
    emission.paste((255, 234, 193), (3 * n, n, 4 * n, 2 * n))
    emission.paste((235, 20, 9), (n, 3 * n, 2 * n, 4 * n))
    emission.paste((190, 91, 12), (2 * n, 2 * n, 3 * n, 3 * n))
    mask = Image.new("L", atlas.size)
    mask.paste(255, (0, 0, n, n))
    for name, image in [("albedo", atlas), ("emissive", emission), ("paint_mask", mask)]:
        buf = io.BytesIO()
        image.save(buf, "PNG")
        replace(folder / f"ambient_vehicle_{name}.png", buf.getvalue())
    names = (
        "paint seal tire steel chrome ivory brass headlight hub grille amber glass bed taillight hills well"
    )
    regions = {key: [i % 4, i // 4] for i, key in enumerate(names.split())}
    layout = dict(size=atlas.width, regions=regions, origin="top-left")
    replace(folder / "ambient_vehicle_layout.json", (json.dumps(layout, indent=2) + "\n").encode())
