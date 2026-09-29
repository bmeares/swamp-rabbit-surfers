#!/usr/bin/env python3
"""Convert game/data into web3/public/data: terrain grid, aerial jpg, atlas, and 256 m gzip tiles.
Frame: x east, z south (game frame, metres, origin at the Liberty Bridge); y = metres above ground_m.
Tile (tx,tz) = floor(x/256), floor(z/256). Tile file (gzip of):
 'W3T1' then sections, each: u32 count then payload
  roads   : per item  u8 cls, u8 flags(bit0 bridge), u16 npts, f32[2*npts]
  bldgs   : per item  u8 type, u8 rsvd, u16 npts, f32 height(<0 unknown), f32[2*npts]
  trees   : per item  u16 x, u16 z (1/256 m in tile), u8 attr   (aerial, STA1 record)
  itrees  : per item  f32 x, f32 z, u8 model, u8 scale*20   (city inventory)
  water   : per item  u16 npts, f32[2*npts]
  lots    : per item  u16 npts, f32[2*npts]
  lamps   : per item  f32 x, f32 z
"""
import json, zlib, struct, gzip, os, sys, math
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
D = os.path.join(ROOT, 'game', 'data')
OUT = os.path.join(ROOT, 'web3', 'public', 'data')
os.makedirs(os.path.join(OUT, 'tiles'), exist_ok=True)
T = 256.0
BB = (-2304.0, -2304.0, 1280.0, 1024.0)   # x0 z0 x1 z1
TX0, TX1 = math.floor(BB[0] / T), math.ceil(BB[2] / T) - 1
TZ0, TZ1 = math.floor(BB[1] / T), math.ceil(BB[3] / T) - 1

tiles = {}
def tile(tx, tz):
    k = (tx, tz)
    if k not in tiles:
        tiles[k] = dict(roads=[], bldgs=[], trees=b'', itrees=[], water=[], lots=[], lamps=[])
    return tiles[k]
def inbb(x, z): return BB[0] <= x < BB[2] and BB[1] <= z < BB[3]
def tk(x, z): return (math.floor(x / T), math.floor(z / T))

# ---- terrain ----
meta = json.load(open(f'{D}/heightmap_4m.json'))
W, H = meta['cols'], meta['rows']
hm = np.frombuffer(zlib.decompress(open(f'{D}/heightmap_4m.bin', 'rb').read()), dtype='<f2').reshape(H, W).astype(np.float32)
tlx, tlz = meta['top_left_x_m'], meta['top_left_z_m']
c0 = int((BB[0] - tlx) // 4); c1 = int((BB[2] - tlx) // 4) + 2
r0 = int((BB[1] - tlz) // 4); r1 = int((BB[3] - tlz) // 4) + 2
sub = hm[r0:r1, c0:c1]
gx0 = tlx + c0 * 4.0 + 2.0; gz0 = tlz + r0 * 4.0 + 2.0     # world centre of grid[0,0]
lo, hi = float(sub.min()), float(sub.max())
q = np.round((sub - lo) / (hi - lo) * 65535).astype('<u2')
tb = struct.pack('<4sIIffffff', b'W3H1', q.shape[1], q.shape[0], gx0, gz0, 4.0, lo, hi, 0.0) + q.tobytes()
open(f'{OUT}/terrain.bin', 'wb').write(gzip.compress(tb, 9))
print('terrain', q.shape, lo, hi)

def hsample(x, z):
    c = min(W - 1, max(0, int((x - tlx) // 4))); r = min(H - 1, max(0, int((z - tlz) // 4)))
    return float(hm[r, c])

# ---- aerial ----
aj = json.load(open(f'{D}/aerial_2m_core.json'))
im = Image.open(f'{D}/aerial_2m_core.png').convert('RGB')
im.save(f'{OUT}/aerial.jpg', quality=78, optimize=True)
aer = dict(x0=aj['top_left_x_m'], z0=aj['top_left_z_m'], px=aj['px_m'], w=im.size[0], h=im.size[1])
# atlas
Image.open(f"{ROOT}/game/assets/v3/textures/surface_atlas.png").convert('RGB').save(f'{OUT}/atlas.png', optimize=True)

# land-cover splat (game control_4m.bin: Terrain3D base/overlay/blend bits) -> RGBA weights grass / mulch / dirt(+gravel) / rock, 4 m px
ctl = np.frombuffer(zlib.decompress(open(f'{D}/control_4m.bin', 'rb').read()), dtype='<u4').reshape(H, W)[r0:r1, c0:c1]
base_id = ((ctl >> 27) & 31).astype(np.int32); ov_id = ((ctl >> 22) & 31).astype(np.int32); bl = ((ctl >> 14) & 255).astype(np.float32) / 255.0
cls_of = np.array([0, 1, 2, 0, 3, 2, 0, 0], dtype=np.int32)      # lawn, forest_floor, dirt, meadow, rock, gravel -> grass, mulch, dirt, rock
spl = np.zeros(ctl.shape + (4,), np.float32)
for cid in range(4):
    spl[..., cid] = (cls_of[np.clip(base_id, 0, 7)] == cid) * (1 - bl) + (cls_of[np.clip(ov_id, 0, 7)] == cid) * bl
Image.fromarray(np.clip(spl * 255 + 0.5, 0, 255).astype(np.uint8), 'RGBA').save(f'{OUT}/landcover.png', optimize=True)
spl_meta = dict(x0=tlx + c0 * 4.0, z0=tlz + r0 * 4.0, px=4.0, w=int(ctl.shape[1]), h=int(ctl.shape[0]))

# ground textures: the game's Terrain3D layers (lawn, forest_floor, dirt, meadow, rock, gravel) mip0 albedo -> webp
_tt = zlib.decompress(open(f'{D}/terrain_tex.bin', 'rb').read()); _chain = sum((512 >> i) ** 2 * 4 for i in range(10))
for _i, _n in enumerate(['lawn', 'forest_floor', 'dirt', 'meadow', 'rock', 'gravel']):
    Image.frombuffer('RGBA', (512, 512), _tt[_i * _chain:_i * _chain + 512 * 512 * 4], 'raw', 'RGBA', 0, 1).convert('RGB').save(f'{OUT}/g_{_n}.webp', quality=82)

# ---- roads / trail / sidewalks ----
world = json.load(open(f'{D}/world.json'))
CLS = {'motorway': 1, 'trunk': 2, 'primary': 3, 'secondary': 4, 'tertiary': 5, 'unclassified': 6, 'residential': 7,
       'living_street': 8, 'pedestrian': 9, 'cycleway': 10}
TRAIL, SIDEWALK = 11, 12
def add_line(pts, cls, flags):
    cur = []; ck = None
    def flush():
        if len(cur) >= 2:
            tile(*ck)['roads'].append((cls, flags, list(cur)))
    for p in pts:
        if not (BB[0] - 100 <= p[0] < BB[2] + 100 and BB[1] - 100 <= p[1] < BB[3] + 100):
            flush(); cur = []; ck = None; continue
        k = tk(*p)
        if ck is None: ck = k; cur = [p]
        elif k != ck:
            cur.append(p); flush()
            ck = k; cur = [cur[-1], p] if False else [p]
            # overlap: begin new chunk with the previous point
        else: cur.append(p)
    flush()
def add_line2(pts, cls, flags, yy=None):   # chunk by tile of segment midpoint, sharing end points
    if len(pts) < 2: return
    cum = [0.0]
    for i in range(1, len(pts)): cum.append(cum[-1] + math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]))
    total = cum[-1] or 1.0
    def yat(px, pz):   # explicit deck height by projected length of the nearest vertex
        j = min(range(len(pts)), key=lambda i: (pts[i][0] - px) ** 2 + (pts[i][1] - pz) ** 2)
        return yy[0] + (yy[1] - yy[0]) * cum[j] / total
    runs = []; cur = [pts[0]]
    def mk(a, b): return tk((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    ck = mk(pts[0], pts[1])
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        k = mk(a, b)
        if k != ck:
            runs.append((ck, cur)); cur = [a]; ck = k
        cur.append(b)
    runs.append((ck, cur))
    for k, r in runs:
        if BB[0] - 50 <= r[0][0] < BB[2] + 50 and BB[1] - 50 <= r[0][1] < BB[3] + 50 and len(r) >= 2 \
           and TX0 <= k[0] <= TX1 and TZ0 <= k[1] <= TZ1:
            if yy is not None:
                tile(*k)['roads'].append((cls, flags | 2, r, yat(*r[0]), yat(*r[-1])))
            else:
                tile(*k)['roads'].append((cls, flags, r, 0.0, 0.0))
nroad = 0
for r in world['roads']:
    if r.get('bridge'):
        pts = r['pts']; ya = hsample(*pts[0]); yb = hsample(*pts[-1])
        add_line2(pts, CLS.get(r['class'], 7), 1, (ya, yb))
    else:
        add_line2(r['pts'], CLS.get(r['class'], 7), 0)
# Liberty Bridge: curved 106 m pedestrian deck (landmarks.json note: (-55,70)..(45,85)); the terrain there is the gorge
A, Bp = (-55.0, 70.0), (45.0, 85.0)
lib = []
for i in range(0, 25):
    u = i / 24
    x = A[0] + (Bp[0] - A[0]) * u; z = A[1] + (Bp[1] - A[1]) * u + 14.0 * math.sin(math.pi * u)
    lib.append([x, z])
ya, yb = max(hsample(*A), 0.0) + 0.6, max(hsample(*Bp), 0.0) + 0.6
print('liberty bridge y', ya, yb)
add_line2(lib, 9, 1, (ya, yb))
for line in world['trail']:
    add_line2(line, TRAIL, 0)
for line in world['sidewalks']:
    add_line2(line, SIDEWALK, 0)
for p in world['lamps']:
    if inbb(*p): tile(*tk(*p))['lamps'].append(p)
for poly in world['water']:
    if all(BB[0] <= p[0] < BB[2] and BB[1] <= p[1] < BB[3] for p in poly[:1]):
        tile(*tk(*poly[0]))['water'].append(poly)
river = [r for r in [world['river']] if r]
# river as a polyline (flag 0x80 in cls)
rv = world['river']
if isinstance(rv[0][0], list):
    for line in rv: add_line2(line, 20, 0)
else:
    add_line2(rv, 20, 0)

# ---- buildings ----
b = open(f'{D}/buildings.bin', 'rb').read()
assert b[:4] == b'SRB1'
n, npnt, ns = struct.unpack_from('<III', b, 4)
o = 16
strs = []
for i in range(ns):
    l = struct.unpack_from('<H', b, o)[0]; o += 2
    strs.append(b[o:o + l].decode()); o += l
off = np.frombuffer(b, '<i4', n + 1, o); o += 4 * (n + 1)
typ = np.frombuffer(b, '<u2', n, o); o += 2 * n
src = np.frombuffer(b, '<u2', n, o); o += 2 * n
flags = np.frombuffer(b, 'u1', n, o); o += n
hh = np.frombuffer(b, '<f4', n, o); o += 4 * n
lv = np.frombuffer(b, '<f4', n, o); o += 4 * n
nb = np.frombuffer(b, '<i4', n, o); o += 4 * n
xy = np.frombuffer(b, '<f8', 2 * npnt, o)
TYPES = sorted(set(strs[t] for t in typ))
print('types', TYPES)
nb_in = 0
for i in range(n):
    a, e = off[i], off[i + 1]
    pts = xy[2 * a:2 * e].reshape(-1, 2)
    cx, cz = pts[:, 0].mean(), pts[:, 1].mean()
    if not inbb(cx, cz): continue
    if flags[i] & 4 == 0: h = float(hh[i])
    elif flags[i] & 8 == 0: h = float(lv[i]) * 3.4
    else: h = -1.0
    ts = strs[typ[i]]
    if pts.shape[0] > 1 and (pts[0] == pts[-1]).all(): pts = pts[:-1]
    if pts.shape[0] < 3: continue
    tile(*tk(cx, cz))['bldgs'].append((TYPES.index(ts), h, pts.astype('<f4')))
    nb_in += 1
print('buildings in scope', nb_in)

# ---- parking lots ----
for l in json.load(open(f'{D}/parking_lots.json')):
    ring = l.get('ring')
    if not ring: continue
    cx = sum(p[0] for p in ring) / len(ring); cz = sum(p[1] for p in ring) / len(ring)
    if inbb(cx, cz): tile(*tk(cx, cz))['lots'].append(ring)

# ---- trees ----
raw = zlib.decompress(open(f'{D}/trees_aerial.bin', 'rb').read())
assert raw[:4] == b'STA1'
nt = struct.unpack_from('<I', raw, 4)[0]
o = 8
ent = []
for i in range(nt):
    tx, tz, first, cnt = struct.unpack_from('<hhII', raw, o); o += 12
    ent.append((tx, tz, first, cnt))
rec0 = o
ntree = 0
for tx, tz, first, cnt in ent:
    if TX0 <= tx <= TX1 and TZ0 <= tz <= TZ1:
        tile(tx, tz)['trees'] = raw[rec0 + 5 * first: rec0 + 5 * (first + cnt)]
        ntree += cnt
print('aerial trees', ntree)
inv = json.load(open(f'{D}/trees_inventory.json'))
ib = open(f'{D}/trees_inventory.bin', 'rb').read()
for i in range(len(ib) // 12):
    x, z, m, age, sc, form = struct.unpack_from('<ffBBBB', ib, 12 * i)
    if inbb(x, z): tile(*tk(x, z))['itrees'].append((x, z, m, sc))

# ---- write tiles ----
def pf(a): return np.asarray(a, dtype='<f4').tobytes()
total = 0; nt_out = 0
for (tx, tz), t in tiles.items():
    if not (TX0 <= tx <= TX1 and TZ0 <= tz <= TZ1): continue
    o = bytearray(b'W3T1')
    o += struct.pack('<I', len(t['roads']))
    for cls, fl, pts, y0, y1 in t['roads']:
        o += struct.pack('<BBH', cls, fl, len(pts)) + pf(pts)
        if fl & 2: o += struct.pack('<ff', y0, y1)
    o += struct.pack('<I', len(t['bldgs']))
    for ty, h, pts in t['bldgs']:
        o += struct.pack('<BBHf', ty, 0, len(pts), h) + pf(pts)
    o += struct.pack('<I', len(t['trees']) // 5) + t['trees']
    o += struct.pack('<I', len(t['itrees']))
    for x, z, m, sc in t['itrees']: o += struct.pack('<ffBB', x, z, m, min(255, sc // 5))
    o += struct.pack('<I', len(t['water']))
    for p in t['water']: o += struct.pack('<H', len(p)) + pf(p)
    o += struct.pack('<I', len(t['lots']))
    for p in t['lots']: o += struct.pack('<H', len(p)) + pf(p)
    o += struct.pack('<I', len(t['lamps'])) + pf(t['lamps'])
    g = gzip.compress(bytes(o), 9)
    open(f'{OUT}/tiles/{tx}_{tz}.tile', 'wb').write(g)
    total += len(g); nt_out += 1
print('tiles', nt_out, 'bytes', total)

# ---- landmarks / heroes / statues that have an optimised glb in public/models ----
MODELS = os.path.join(ROOT, 'web3', 'public', 'models')
lms = []
for l in json.load(open(f'{D}/landmarks.json')):
    if not inbb(l['x'], l['z']) or l.get('hidden'): continue
    gid = 'falls_core' if l['id'] == 'falls_park' else l['id']
    f = None
    for cand in (f'lm_{gid}', f'prop_{os.path.basename(l.get("model","")).replace(".glb","")}'):
        if os.path.exists(f'{MODELS}/{cand}.glb'): f = cand; break
    if f is None and l['id'] == 'shoeless_joe_statue': f = 'prop_statue_shoeless_joe'
    if f: lms.append(dict(id=l['id'], glb=f, x=l['x'], z=l['z'], h=l['heading_deg']))
heroes = []
for e in json.load(open(f'{D}/v3_hero_facades.json'))['entries']:
    if os.path.exists(f"{MODELS}/hero_{e['id']}.glb"):
        heroes.append(dict(id=e['id'], glb='hero_' + e['id'], pos=e['position'], anchor=e['anchor_xz']))
print('landmarks', [l['id'] for l in lms], 'heroes', [h['id'] for h in heroes])
# ---- meta ----
lm = json.load(open(f'{D}/landmarks.json'))
route = []
src_bench = open(f'{ROOT}/game/debug/bench.gd').read()
import re
for m in re.finditer(r'Vector2\((-?\d+), (-?\d+)\)', src_bench.split('const BACKUP')[0]):
    route.append([int(m.group(1)), int(m.group(2))])
route[0] = [0, 92]
json.dump(dict(start=[0, 92.1], bbox=BB, tile=T, tx=[TX0, TX1], tz=[TZ0, TZ1], lm_models=lms, heroes=heroes, types=TYPES, aerial=aer, splat=spl_meta, ground_m=meta['ground_m'],
               route=route, landmarks=[dict(id=l['id'], name=l['name'], x=l['x'], z=l['z'], h=l.get('heading_deg', 0)) for l in lm
                                         if inbb(l['x'], l['z'])]),
          open(f'{OUT}/meta.json', 'w'))
