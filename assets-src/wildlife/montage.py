"""Assemble render_strip.py tiles: one row per clip, 4 frames per row, labelled.
python3 assets-src/wildlife/montage.py <tile_dir> <name> <view> <out.png>"""
import sys, json, os
from PIL import Image, ImageDraw
d, name, view, out = sys.argv[1:5]
info = json.load(open(os.path.join(d, "%s__%s.json" % (name, view))))
rows = {}
for e in info:
    rows.setdefault(e["clip"], []).append(e)
ims = {e["file"]: Image.open(e["file"]).convert("RGB") for e in info}
w, h = next(iter(ims.values())).size
cols = max(len(r) for r in rows.values())
lab = 22
M = Image.new("RGB", (w * cols, (h + lab) * len(rows)), (250, 247, 240))
dr = ImageDraw.Draw(M)
for ri, (clip, es) in enumerate(rows.items()):
    for ci, e in enumerate(es):
        M.paste(ims[e["file"]], (ci * w, ri * (h + lab) + lab))
        dr.text((ci * w + 6, ri * (h + lab) + 5), "%s  %s  f%d" % (name, clip, e["frame"]), fill=(40, 30, 20))
M.save(out)
print(out, M.size)
