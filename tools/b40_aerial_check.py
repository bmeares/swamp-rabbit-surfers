#!/usr/bin/env python3
"""b40 HERO: SC RFA aerial crops with game footprints (red) and the trail centrelines (yellow) drawn over them.
python3 tools/b40_aerial_check.py <removed.txt (check_b40_srt_buildings "removed at" lines)> <outdir>"""
import json, math, os, re, sys, io, urllib.request
from PIL import Image, ImageDraw
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
LAT0, LON0 = 34.84545, -82.40113
def ll(x, z):
    return LAT0 - z / 110574.0, LON0 + x / (111320.0 * math.cos(math.radians(LAT0)))
def tile_xy(lat, lon, zm):
    n = 2 ** zm
    return (lon + 180) / 360 * n, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
CACHE = {}
def tile(zm, x, y):
    k = (zm, x, y)
    if k not in CACHE:
        url = f"https://api.swamprabbitanalytics.com/tiles/sc/{zm}/{y}/{x}"
        try:
            CACHE[k] = Image.open(io.BytesIO(urllib.request.urlopen(url, timeout=20).read())).convert("RGB")
        except Exception as e:
            CACHE[k] = Image.new("RGB", (256, 256), (60, 0, 60))
    return CACHE[k]
def crop(cx, cz, half, zm=19):
    lat, lon = ll(cx, cz)
    fx, fy = tile_xy(lat, lon, zm)
    mpp = 156543.03 * math.cos(math.radians(lat)) / 2 ** zm
    hp = half / mpp
    x0, y0 = fx * 256 - hp, fy * 256 - hp
    W = int(2 * hp)
    img = Image.new("RGB", (W, W))
    for tx in range(int(x0 // 256), int((x0 + W) // 256) + 1):
        for ty in range(int(y0 // 256), int((y0 + W) // 256) + 1):
            img.paste(tile(zm, tx, ty), (int(tx * 256 - x0), int(ty * 256 - y0)))
    def px(x, z):
        la, lo = ll(x, z)
        a, b = tile_xy(la, lo, zm)
        return a * 256 - x0, b * 256 - y0
    return img, px
world = json.load(open(os.path.join(ROOT, "game/data/world.json")))
os.makedirs(sys.argv[2], exist_ok=True)
for line in open(sys.argv[1]):
    m = re.search(r"removed at \(([-\d.]+), ([-\d.]+)\) (\S+) .*a=(\d+) pts=(\[.*\])", line)
    if not m:
        continue
    cx, cz, kind, area = float(m[1]), float(m[2]), m[3], int(m[4])
    pts = json.loads(m[5])
    half = max(40.0, math.sqrt(area) * 1.5)
    img, px = crop(cx, cz, half)
    d = ImageDraw.Draw(img)
    for l in world["trail"]:
        if any(abs(p[0] - cx) < half * 1.5 and abs(p[1] - cz) < half * 1.5 for p in l):
            d.line([px(*p) for p in l], fill=(255, 230, 0), width=3)
    d.polygon([px(*p) for p in pts], outline=(255, 0, 0), width=3)
    d.text((6, 6), f"{kind} a={area} at ({cx:.0f},{cz:.0f})", fill=(255, 255, 255))
    img.save(os.path.join(sys.argv[2], f"removed_{cx:.0f}_{cz:.0f}.jpg"), quality=85)
    print("wrote", cx, cz, kind, area)
