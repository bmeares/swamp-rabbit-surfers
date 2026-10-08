#!/usr/bin/env python3
"""b40 CHAR: labelled contact sheets and the unlabelled recognition lineup from tools/render_b40_char.gd stills.
   python3 tools/b40_char_sheets.py <dir with kit/ and old/>"""
import sys
from PIL import Image, ImageDraw, ImageFont

IDS = ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "shanna_raines", "cameron_campbell"]
NAMES = ["Main St Mike", "Steve Eager", "Shannon Lavrin", "Mary McGowan", "Tina Belge", "Knox White", "Shanna Raines", "Cameron Campbell"]
FONT = ImageFont.truetype("/usr/share/fonts/liberation-sans-fonts/LiberationSans-Regular.ttf", 22)


def sheet(files, labels, out, cell=300):
    img = Image.new("RGB", (cell * 4, (cell + 32) * 2), "white")
    d = ImageDraw.Draw(img)
    for i, (f, l) in enumerate(zip(files, labels)):
        im = Image.open(f).convert("RGB").resize((cell, cell))
        x, y = (i % 4) * cell, (i // 4) * (cell + 32)
        img.paste(im, (x, y + 32))
        d.text((x + 8, y + 4), l, fill="black", font=FONT)
    img.save(out)


def before_after(root, shot, out, cell=260):
    img = Image.new("RGB", (cell * 8, (cell + 32) * 2), "white")
    d = ImageDraw.Draw(img)
    for r, mode in enumerate(["old", "kit"]):
        for i, pid in enumerate(IDS):
            im = Image.open(f"{root}/{mode}/{pid}_{shot}.png").convert("RGB").resize((cell, cell))
            img.paste(im, (i * cell, r * (cell + 32) + 32))
            d.text((i * cell + 6, r * (cell + 32) + 4), ("b39 " if mode == "old" else "b40 ") + NAMES[i], fill="black", font=FONT)
    img.save(out)


root = sys.argv[1]
key = [l.split(" = ") for l in open(f"{root}/kit/lineup_key.txt").read().splitlines()]
order = [IDS[NAMES.index(k[1])] for k in key]
for mode in ["kit", "old"]:
    for s in ["face", "stage", "far"]:
        sheet([f"{root}/{mode}/{i}_{s}.png" for i in IDS], NAMES, f"{root}/{mode}/contact_{s}.png")
for s in ["face", "stage", "far"]:
    sheet([f"{root}/kit/{i}_{s}.png" for i in order], [k[0] for k in key], f"{root}/kit/lineup_test_{s}.png")
    before_after(root, s, f"{root}/before_after_{s}.png")
print("sheets ->", root)
