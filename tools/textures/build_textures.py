#!/usr/bin/env python3
"""Build the PS2-style surface atlas from Bennett's own photos (Immich library, reference-then-crop).

Each SPECS entry: a cell name, a source photo file name (found under ~/data_pool/immich/library), and a crop box in
fractions of the EXIF-upright photo (x0, y0, x1, y1). Crops are flat surface patches only (no people, plates, signs).
Per cell: crop -> downscale to CELL px -> make seamlessly tileable (offset by half, blend the cross with a soft
feathered mask against the original) -> normalise exposure a little toward the cell's target mean (photos differ in
light; the shaders tint) -> quantise to 5 bits per channel with a fixed 4x4 ordered dither (PS2 look).
Cells pack into game/assets/v3/textures/surface_atlas.png (4 x 4 x CELL). manifest.json records source -> cell.

Run: python3 tools/textures/build_textures.py [--preview]   (needs Pillow, numpy)
"""
import glob, json, os, sys
import numpy as np
from PIL import Image, ImageOps

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/assets/v3/textures + game/world/surface_atlas.gdshaderinc")  # b36: real data build only with --write (docs/TESTING.md)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LIB = os.path.expanduser("~/data_pool/immich/library")
OUT = f"{ROOT}/game/assets/v3/textures"
CELL = 128
COLS = 4

# name: (photo, box, target mean sRGB 0..1 or None to keep the photo's exposure, note)
SPECS = [
    ("brick_red", "PXL_20230325_152742558.jpg", (0.40, 0.02, 0.667, 0.22), None, "Huguenot Mill wall, Greenville mill brick"),
    ("brick_gray", "PXL_20251220_211338609.jpg", (0.83, 0.25, 1.00, 0.65), None, "gray brick wall, downtown"),
    ("painted_wall", "PXL_20230318_185010652.jpg", (0.60, 0.30, 0.95, 0.55), None, "painted white brick/stucco wall, West End lot"),
    ("concrete", "PXL_20250308_202414267.MP.jpg", (0.25, 0.62, 0.80, 0.95), None, "poured sidewalk slab, Augusta Rd area"),
    ("pavers", "PXL_20260125_021020861.jpg", (0.10, 0.10, 0.70, 0.55), None, "stamped-concrete plaza pavers, Falls/RiverPlace"),
    ("asphalt_worn", "PXL_20251102_185247600.jpg", (0.10, 0.02, 0.60, 0.50), None, "worn cracked street asphalt"),
    ("asphalt_fresh", "PXL_20231006_211606490.jpg", (0.32, 0.52, 0.68, 0.72), None, "Swamp Rabbit Trail asphalt"),
    ("asphalt_crack", "PXL_20251102_185137432.jpg", (0.20, 0.55, 0.80, 1.00), None, "cracked patched street asphalt"),
    ("granite", "PXL_20260215_203504621.jpg", (0.05, 0.05, 0.70, 0.60), None, "Falls Park granite slabs"),
    ("grass", "PXL_20230804_213834513.jpg", (0.05, 0.55, 0.45, 0.95), None, "mown lawn, Falls Park"),
    ("mulch", "PXL_20240718_130625085.jpg", (0.02, 0.72, 0.30, 0.95), None, "dark garden mulch bed"),
    ("shingle", "PXL_20250412_183650563.jpg", (0.33, 0.30, 0.45, 0.42), None, "roof shingle courses, Greenville house"),
    ("metal", "PXL_20260201_185633813.jpg", (0.60, 0.45, 0.75, 0.65), None, "standing-seam / board-and-batten panel (tan shed)"),
    ("roof_flat", "PXL_20230806_194002798.jpg", (0.10, 0.78, 0.60, 1.00), None, "flat roof / parking deck membrane"),
    ("concrete_b", "PXL_20251001_222741900.jpg", (0.10, 0.05, 0.50, 0.45), None, "second concrete slab (edge has verge grass: not used by shaders)"),
    ("dirt", "PXL_20241014_194706088.jpg", (0.20, 0.45, 0.80, 1.00), None, "packed trail dirt"),
]


def find(name):
    hit = glob.glob(f"{LIB}/**/{name}", recursive=True)
    if not hit:
        sys.exit("missing photo " + name)
    return hit[0]


def tileable(a):
    """Offset by half so the seams cross the middle, then hide that cross by blending the un-offset image back in
    with a mask that is 1 at the centre of each half-axis (away from the new seams) and 0 on the seams."""
    h, w = a.shape[:2]
    o = np.roll(a, (h // 2, w // 2), (0, 1))
    y = np.abs(np.linspace(-1, 1, h))[:, None]
    x = np.abs(np.linspace(-1, 1, w))[None, :]
    # original image is continuous away from its borders (|x|,|y| small); offset one away from the cross
    m = np.clip(1.0 - np.maximum(x, y) * 1.0, 0, 1)
    m = np.clip((1.0 - np.maximum(x, y)) * 1.6, 0, 1)[..., None]
    m = m * m * (3 - 2 * m)
    return a * m + o * (1 - m)


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16.0 - 0.5


def quantise(a, bits=5):
    h, w = a.shape[:2]
    lv = (1 << bits) - 1
    d = np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w, None] / lv
    return np.clip(np.round(np.clip(a + d * 0.6, 0, 1) * lv) / lv, 0, 1)


def main():
    rows = (len(SPECS) + COLS - 1) // COLS
    atlas = np.zeros((rows * CELL, COLS * CELL, 3), np.float32)
    manifest = {"cell_px": CELL, "cols": COLS, "atlas": "surface_atlas.png", "cells": {}}
    for idx, (name, photo, box, target, note) in enumerate(SPECS):
        im = ImageOps.exif_transpose(Image.open(find(photo))).convert("RGB")
        w, h = im.size
        c = im.crop((int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)))
        s = min(c.size)
        c = c.crop(((c.width - s) // 2, (c.height - s) // 2, (c.width - s) // 2 + s, (c.height - s) // 2 + s))
        c = c.resize((CELL, CELL), Image.LANCZOS)
        a = np.asarray(c).astype(np.float32) / 255.0
        # flatten the low-frequency gradient (light falloff) so the tile does not show a vignette when repeated
        blur = np.asarray(c.resize((4, 4), Image.BILINEAR).resize((CELL, CELL), Image.BICUBIC)).astype(np.float32) / 255.0
        a = np.clip(a - blur + blur.mean((0, 1)), 0, 1)
        a = tileable(a)
        a = quantise(a)
        cx, cy = idx % COLS, idx // COLS
        atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL] = a
        manifest["cells"][name] = {"index": idx, "col": cx, "row": cy, "source_photo": photo, "crop_box": box, "note": note,
                                    "mean_srgb": [round(float(v), 3) for v in a.mean((0, 1))],
                                    "mean_linear_luma": round(float((np.power(a, 2.2) @ np.array([0.299, 0.587, 0.114])).mean()), 4)}
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((atlas * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/surface_atlas.png", optimize=True)
    json.dump(manifest, open(f"{ROOT}/tools/textures/manifest.json", "w"), indent=1)
    json.dump(manifest, open(f"{OUT}/surface_atlas.json", "w"), indent=1)
    luma = [0.5] * (rows * COLS)
    names = []
    for n, v in manifest["cells"].items():
        luma[v["index"]] = v["mean_linear_luma"]
        names.append("%s=%d" % (n, v["index"]))
    inc = ("// GENERATED by tools/textures/build_textures.py - do not edit. Cells: " + " ".join(names) + "\n"
           "uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;\n"
           "const float ATLAS_LUMA[%d] = float[%d](%s);\n" % (len(luma), len(luma), ", ".join("%.4f" % x for x in luma)) +
           "// One sample of a cell, tiled over uv (1 = one whole tile). dx, dy are the caller's screen-space gradients of the un-fractured uv (computed outside any branch), so mips are right;\n"
           "// the half-texel inset keeps bilinear taps inside the cell.\n"
           "vec3 atlas_rgb(int cell, vec2 uv, vec2 dx, vec2 dy) {\n"
           "\tvec2 org = vec2(float(cell %% %d), float(cell / %d));\n" % (COLS, COLS) +
           "\tvec2 f = mix(vec2(0.5 / %d.0), vec2(1.0 - 0.5 / %d.0), fract(uv));\n" % (CELL, CELL) +
           "\treturn textureGrad(atlas, (org + f) / %d.0, dx / %d.0, dy / %d.0).rgb;\n}\n" % (COLS, COLS, COLS) +
           "// Luminance of the cell relative to its own mean: multiply a colour by this to give it the photo's grain.\n"
           "float atlas_detail(int cell, vec2 uv, vec2 dx, vec2 dy) {\n"
           "\tfloat detail = dot(atlas_rgb(cell, uv, dx, dy), vec3(0.299, 0.587, 0.114)) / ATLAS_LUMA[cell];\n"
           "\t// Coarse atlas mips mix neighboring materials; resolve distant grain to its own mean.\n"
           "\tfloat footprint = max(length(dx), length(dy));\n"
           "\treturn mix(detail, 1.0, smoothstep(0.125, 0.5, footprint));\n}\n")
    open(f"{ROOT}/game/world/surface_atlas.gdshaderinc", "w").write(inc)
    print("atlas", atlas.shape, os.path.getsize(f"{OUT}/surface_atlas.png"), "bytes")


main()
