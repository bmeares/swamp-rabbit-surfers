#!/usr/bin/env python3
"""b39 WORLD: tree sources over the SC RFA aerial (read-only; writes a JPEG to build/).

python3 tools/b39_tree_overlay.py X0 Z0 X1 Z1 OUT.jpg [--z=18]
Draws: park polygons (world.json parks, yellow), aerial forest records (trees_aerial.bin, red dots), city inventory
(trees_inventory.bin, cyan), unity_landscape.json (magenta), over the z18 aerial mosaic. Game frame: x east, z = -north
(TM at the Liberty Bridge, tools/osm/osm_to_world.py project()).
"""
import io, json, math, os, struct, sys, urllib.request, zlib
from PIL import Image, ImageDraw
from pyproj import Transformer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LAT0, LON0 = 34.84545, -82.40113
INV = Transformer.from_crs(f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs",
                           "EPSG:4326", always_xy=True)
URL = 'https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}'
CACHE = '/tmp/b39_sc_tiles'


def game_ll(x, z):
    lon, lat = INV.transform(x, -z)
    return lat, lon


def ll_px(lat, lon, z):
    n = 256 * (1 << z)
    px = (lon + 180) / 360 * n
    py = (1 - math.log(math.tan(math.radians(lat)) + 1 / math.cos(math.radians(lat))) / math.pi) / 2 * n
    return px, py


def tile(z, x, y):
    p = f'{CACHE}/{z}_{y}_{x}.jpg'
    if not os.path.exists(p):
        os.makedirs(CACHE, exist_ok=True)
        req = urllib.request.Request(URL.format(z=z, x=x, y=y), headers={'User-Agent': 'srs-b39'})
        open(p, 'wb').write(urllib.request.urlopen(req, timeout=30).read())
    return Image.open(p).convert('RGB')


def aerial_trees(x0, z0, x1, z1):
    meta = json.load(open(f'{ROOT}/game/data/trees_aerial.json'))
    raw = zlib.decompress(open(f'{ROOT}/game/data/trees_aerial.bin', 'rb').read())
    n = struct.unpack_from('<I', raw, 4)[0]
    buf = 8 + n * 12
    out = []
    for i in range(n):
        tx, tz, first, cnt = struct.unpack_from('<hhII', raw, 8 + i * 12)
        if (tx + 1) * 256 < x0 or tx * 256 > x1 or (tz + 1) * 256 < z0 or tz * 256 > z1:
            continue
        for j in range(cnt):
            x, z, a = struct.unpack_from('<HHB', raw, buf + (first + j) * 5)
            gx, gz = tx * 256 + x / 256.0, tz * 256 + z / 256.0
            if x0 <= gx <= x1 and z0 <= gz <= z1:
                out.append((gx, gz, a))
    return out


def inv_trees(x0, z0, x1, z1):
    b = open(f'{ROOT}/game/data/trees_inventory.bin', 'rb').read()
    out = []
    for i in range(len(b) // 12):
        x, z, m, a, s, f = struct.unpack_from('<ffBBBB', b, i * 12)
        if x0 <= x <= x1 and z0 <= z <= z1:
            out.append((x, z))
    return out


def main():
    x0, z0, x1, z1 = map(float, sys.argv[1:5])
    out = sys.argv[5]
    zl = 18
    for a in sys.argv[6:]:
        if a.startswith('--z='):
            zl = int(a[4:])
    corners = [ll_px(*game_ll(x, z), zl) for x, z in ((x0, z0), (x1, z0), (x0, z1), (x1, z1))]
    pxa, pxb = min(c[0] for c in corners), max(c[0] for c in corners)
    pya, pyb = min(c[1] for c in corners), max(c[1] for c in corners)
    tx0, tx1, ty0, ty1 = int(pxa // 256), int(pxb // 256), int(pya // 256), int(pyb // 256)
    W, H = (tx1 - tx0 + 1) * 256, (ty1 - ty0 + 1) * 256
    img = Image.new('RGB', (W, H))
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            try:
                img.paste(tile(zl, tx, ty), ((tx - tx0) * 256, (ty - ty0) * 256))
            except Exception as e:
                print('tile', tx, ty, e)
    d = ImageDraw.Draw(img)

    def P(x, z):
        px, py = ll_px(*game_ll(x, z), zl)
        return px - tx0 * 256, py - ty0 * 256
    w = json.load(open(f'{ROOT}/game/data/world.json'))
    for i, poly in enumerate(w['parks']):
        if any(x0 <= q[0] <= x1 and z0 <= q[1] <= z1 for q in poly):
            d.line([P(*q) for q in poly + poly[:1]], fill=(255, 230, 0), width=2)
            cx = sum(q[0] for q in poly) / len(poly); cz = sum(q[1] for q in poly) / len(poly)
            d.text(P(cx, cz), f'park{i}', fill=(255, 255, 0))
    r = 2
    ae = aerial_trees(x0, z0, x1, z1)
    for x, z, a in ae:
        px, py = P(x, z)
        d.ellipse((px - r, py - r, px + r, py + r), fill=(255, 40, 40))
    iv = inv_trees(x0, z0, x1, z1)
    for x, z in iv:
        px, py = P(x, z)
        d.ellipse((px - r, py - r, px + r, py + r), fill=(0, 255, 255))
    ul = json.load(open(f'{ROOT}/game/data/unity_landscape.json'))
    for x, z in ul:
        px, py = P(x, z)
        d.ellipse((px - r, py - r, px + r, py + r), fill=(255, 0, 255))
    # 100 m grid labels
    for gx in range(int(x0 // 100 * 100), int(x1) + 1, 100):
        d.text(P(gx, z0), str(gx), fill=(255, 255, 255))
    for gz in range(int(z0 // 100 * 100), int(z1) + 1, 100):
        d.text(P(x0, gz), str(gz), fill=(255, 255, 255))
    a, b = P(x0, z0), P(x1, z1)
    img = img.crop((int(min(a[0], b[0])), int(min(a[1], b[1])), int(max(a[0], b[0])), int(max(a[1], b[1]))))
    if img.width > 1400:
        img = img.resize((1400, int(img.height * 1400 / img.width)))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    img.save(out, quality=80)
    print(out, 'aerial', len(ae), 'inventory', len(iv), 'landscape', len(ul))


if __name__ == '__main__':
    main()
