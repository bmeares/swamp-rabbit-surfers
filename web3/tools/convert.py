#!/usr/bin/env python3
"""Convert game/data into web3/public/data: terrain grid, aerial jpg, atlas, and 256 m gzip tiles.
Frame: x east, z south (game frame, metres, origin at the Liberty Bridge); y = metres above ground_m.
Tile (tx,tz) = floor(x/256), floor(z/256). Tile file (gzip of):
 'W3T1' then sections, each: u32 count then payload
  roads   : per item  u8 cls, u8 flags(bit0 bridge line, bit1 explicit y), u16 npts, f32[2*npts], if bit1: f32[npts] y, u8[npts] bridge, pad to 4
  bldgs   : per item  u8 type, u8 rsvd, u16 npts, f32 height(<0 unknown), f32[2*npts]
  trees   : per item  u16 x, u16 z (1/256 m in tile), u8 attr   (aerial, STA1 record)
  itrees  : per item  f32 x, f32 z, u8 model, u8 scale*20   (city inventory)
  water   : per item  u16 npts, f32 level, f32[2*npts]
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
BB = (-2304.0, -2304.0, 1536.0, 1024.0)   # x0 z0 x1 z1
TX0, TX1 = math.floor(BB[0] / T), math.ceil(BB[2] / T) - 1
TZ0, TZ1 = math.floor(BB[1] / T), math.ceil(BB[3] / T) - 1

tiles = {}
def tile(tx, tz):
    k = (tx, tz)
    if k not in tiles:
        tiles[k] = dict(roads=[], bldgs=[], trees=b'', itrees=[], water=[], lots=[], lamps=[], signals=[])
    return tiles[k]
def inbb(x, z): return BB[0] <= x < BB[2] and BB[1] <= z < BB[3]
def tk(x, z): return (math.floor(x / T), math.floor(z / T))

# ---- raw terrain sub-grid ----
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import terrain as TER
from scipy.ndimage import gaussian_filter
meta = json.load(open(f'{D}/heightmap_4m.json'))
W, H = meta['cols'], meta['rows']
hm = np.frombuffer(zlib.decompress(open(f'{D}/heightmap_4m.bin', 'rb').read()), dtype='<f2').reshape(H, W).astype(np.float32)
tlx, tlz = meta['top_left_x_m'], meta['top_left_z_m']
c0 = int((BB[0] - tlx) // 4); c1 = int((BB[2] - tlx) // 4) + 2
r0 = int((BB[1] - tlz) // 4); r1 = int((BB[3] - tlz) // 4) + 2
sub = hm[r0:r1, c0:c1]
gx0 = tlx + c0 * 4.0 + 2.0; gz0 = tlz + r0 * 4.0 + 2.0     # world centre of grid[0,0]

# ---- aerial (far-field colour reference only; the web build paints stylised ground) ----
aj = json.load(open(f'{D}/aerial_2m_core.json'))
aer = dict(x0=aj['top_left_x_m'], z0=aj['top_left_z_m'], px=aj['px_m'], w=1, h=1)

# ---- layout: lines ----
world = json.load(open(f'{D}/world.json'))
CLS = {'motorway': 1, 'trunk': 2, 'primary': 3, 'secondary': 4, 'tertiary': 5, 'unclassified': 6, 'residential': 7,
       'living_street': 8, 'pedestrian': 9, 'cycleway': 10}
TRAIL, SIDEWALK = 11, 12
def near_bb(pts, m=60):
    return any(BB[0] - m <= p[0] < BB[2] + m and BB[1] - m <= p[1] < BB[3] + m for p in pts)
LINES = []   # (cls, pts, flagged bridge)
for r in world['roads']:
    if near_bb(r['pts']): LINES.append((CLS.get(r['class'], 7), r['pts'], bool(r.get('bridge'))))
# Liberty geometry and collision use the authored Godot model, not a second road ribbon.
falls_plan = json.load(open(f'{D}/falls_district.json'))['tiers']
falls_lm = next(l for l in json.load(open(f'{D}/landmarks.json')) if l['id'] == 'liberty_bridge')
fa = math.radians(-falls_lm['heading_deg']); fc, fs = math.cos(fa), math.sin(fa)
foy = float(falls_plan['origin_y'])
def falls_point(x, z, y):
    return [falls_lm['x'] + fc*x + fs*z, foy+y, falls_lm['z'] - fs*x + fc*z]
bridge_angle = math.atan2(4.2,102.034)
bridge_pts = []
for i in range(161):
    t = -106/180 + (106/90)*i/160
    x, z = 90*math.sin(t), 90-90*math.cos(t)
    bridge_pts.append(falls_point(x*math.cos(bridge_angle),z,5.7+x*math.sin(bridge_angle)))
falls_walks = [dict(id='liberty_bridge',points=bridge_pts,width=3.7,visible=False)]
for path in falls_plan['paths']:
    P = np.array(path['pts'], dtype=float)
    dense = [P[0]]
    for a,b in zip(P[:-1],P[1:]):
        count = max(1,math.ceil(float(np.linalg.norm(b-a))))
        dense.extend(a+(b-a)*j/count for j in range(1,count+1))
    P = np.array(dense)
    for _ in range(2): P[1:-1] = P[:-2]*.25 + P[1:-1]*.5 + P[2:]*.25
    lengths = np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]
    y0 = path.get('y_start',falls_plan['stairs'][0]['flights'][-1]['y1'])
    y1 = path['y_end_nat'] + .055
    points = [falls_point(float(q[0]),float(q[1]),float(y0+(y1-y0)*u/lengths[-1])) for q,u in zip(P,lengths)]
    falls_walks.append(dict(id=path['id'],points=points,width=path['width_m'],visible=True))
for l in world['trail']:
    if near_bb(l): LINES.append((TRAIL, l, False))
for l in world['sidewalks']:
    if near_bb(l, 20) and len(l) >= 2: LINES.append((SIDEWALK, l, False))
RIVERS = []
rv = world['river']
for line in (rv if isinstance(rv[0][0], list) else [rv]):
    if near_bb(line): RIVERS.append(line)
PONDS = [p for p in world['water'] if len(p) >= 3 and near_bb(p, 0)]
print('lines', len(LINES), 'rivers', len(RIVERS), 'ponds', len(PONDS))

# ---- buildings (parsed early: terrain pads + land cover need the footprints) ----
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
BL = []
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
    BL.append((TYPES.index(ts), h, pts.astype('<f4')))
print('buildings in scope', len(BL))
# drop stacked / duplicate footprints (building:part overlaps z-fight their coincident walls): a footprint whose centroid lies inside a
# bigger one is dropped when it is not taller; equal-area near-duplicates keep the taller
def _area(P): return 0.5 * abs(np.dot(P[:, 0], np.roll(P[:, 1], 1)) - np.dot(P[:, 1], np.roll(P[:, 0], 1)))
def _pip(P, x, z):
    ins = False
    for i in range(len(P)):
        a = P[i]; b = P[i - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]: ins = not ins
    return ins
_meta = [(_area(P), P.mean(axis=0), h if h > 0 else 6.0) for _, h, P in BL]
_cells = {}
for i, (A_, c_, h_) in enumerate(_meta): _cells.setdefault((int(c_[0] // 40), int(c_[1] // 40)), []).append(i)
_drop = set()
for i, (A_, c_, h_) in enumerate(_meta):
    P_i = BL[i][2]
    for dx in (-1, 0, 1):
        for dz in (-1, 0, 1):
            for j in _cells.get((int(c_[0] // 40) + dx, int(c_[1] // 40) + dz), []):
                if j == i or j in _drop: continue
                A2, c2, h2 = _meta[j]
                if A2 < A_ * 0.999 or (abs(A2 - A_) < 0.5 and j > i): continue
                if h_ > h2 + 0.5 and A2 > A_ * 1.05: continue      # a taller part inside a lower footprint stays
                if _pip(BL[j][2], c_[0], c_[1]): _drop.add(i)
BL = [b for k, b in enumerate(BL) if k not in _drop]
print('dropped stacked footprints', len(_drop), 'kept', len(BL))
# Native kits and filtered City models replace their procedural duplicates in both render and collision.
from shapely.geometry import Polygon
from shapely.strtree import STRtree
NATIVE=json.load(open(f'{OUT}/native_scenery.json'))
polygons=[Polygon(r).buffer(0) for b in NATIVE['city'] for r in b['footprint'] if len(r)>=4]
polygons += [Polygon(box['pts']).buffer(0) for k in NATIVE['kits'] for box in k['boxes']]
polygons=[p for p in polygons if p.area>.1]
index=STRtree(polygons)
def native_replaces(pts):
 p=Polygon(pts).buffer(0)
 return any(p.intersection(polygons[i]).area > p.area*.25 for i in index.query(p))
BL=[b for b in BL if not native_replaces(b[2])]
print('Procedural footprints after shared native replacement',len(BL))


# ---- smoothed / conformed terrain ----
LOTS = [l['ring'] for l in json.load(open(f'{D}/parking_lots.json')) if l.get('ring') and inbb(*np.mean(l['ring'], axis=0))]
TRN = TER.build(sub, gx0, gz0, LINES, RIVERS, PONDS, [p for _, _, p in BL], LOTS, log=lambda s: print('  terrain:', s, flush=True))
Hs = TRN['H']
lo, hi = float(Hs.min()), float(Hs.max())
q = np.round((Hs - lo) / (hi - lo) * 65535).astype('<u2')
tb = struct.pack('<4sIIffffff', b'W3H1', q.shape[1], q.shape[0], gx0, gz0, 4.0, lo, hi, 0.0) + q.tobytes()
open(f'{OUT}/terrain.bin', 'wb').write(gzip.compress(tb, 9))
print('terrain', q.shape, lo, hi, 'bytes', len(gzip.compress(tb, 9)))
def hsample(x, z): return float(TER.Grid(Hs, gx0, gz0).at(x, z)[0])
try:
    from PIL import Image as _I
    dz_, dx_ = np.gradient(Hs, 4.0); sl_ = np.arctan(np.hypot(dx_, dz_)); as_ = np.arctan2(-dz_, dx_)
    hsd = np.clip(np.sin(.78) * np.cos(sl_) + np.cos(.78) * np.sin(sl_) * np.cos(5.5 - as_), 0, 1)
    _I.fromarray((hsd[::2, ::2] * 255).astype(np.uint8)).save('/tmp/claude-1000/hs_new.png')
except Exception as e: print(e)

# ---- land-cover splat: R grass, G mulch/forest floor, B dirt/gravel, A paved (rock class, dense-building ground) ----
ctl = np.frombuffer(zlib.decompress(open(f'{D}/control_4m.bin', 'rb').read()), dtype='<u4').reshape(H, W)[r0:r1, c0:c1]
base_id = ((ctl >> 27) & 31).astype(np.int32); ov_id = ((ctl >> 22) & 31).astype(np.int32); bl_ = ((ctl >> 14) & 255).astype(np.float32) / 255.0
cls_of = np.array([0, 1, 2, 0, 3, 2, 0, 0], dtype=np.int32)      # lawn, forest_floor, dirt, meadow, rock, gravel -> grass, mulch, dirt, paved(rock)
spl = np.zeros(ctl.shape + (4,), np.float32)
for cid in range(4):
    spl[..., cid] = (cls_of[np.clip(base_id, 0, 7)] == cid) * (1 - bl_) + (cls_of[np.clip(ov_id, 0, 7)] == cid) * bl_
ny_, nx_ = Hs.shape
covr = np.zeros((ny_, nx_), np.float32)
for ty_, h_, P in BL:
    Ar = 0.5 * abs(np.dot(P[:, 0], np.roll(P[:, 1], 1)) - np.dot(P[:, 1], np.roll(P[:, 0], 1)))
    ci = int((P[:, 0].mean() - gx0) / 4.0 + 0.5); cj = int((P[:, 1].mean() - gz0) / 4.0 + 0.5)
    if 0 <= ci < nx_ and 0 <= cj < ny_: covr[cj, ci] += Ar / 16.0
covr0 = covr.copy(); covr = gaussian_filter(covr, 2.2) * 1.0
paved = TER.smoothstep(0.10, 0.34, covr).astype(np.float32)
urban = TER.smoothstep(0.05, 0.18, gaussian_filter(covr0, 7.0)).astype(np.float32)
roadside = TER.smoothstep(0.30, 0.75, TRN['cover']).astype(np.float32)
paved = np.maximum(paved, urban * roadside)
spl = spl * (1 - paved[..., None])
spl[..., 3] = np.clip(spl[..., 3] + paved, 0, 1)
Image.fromarray(np.clip(spl * 255 + 0.5, 0, 255).astype(np.uint8), 'RGBA').save(f'{OUT}/landcover.png', optimize=True)
spl_meta = dict(x0=gx0 - 2.0, z0=gz0 - 2.0, px=4.0, w=int(ctl.shape[1]), h=int(ctl.shape[0]))

# ---- write road / trail / sidewalk lines (explicit y where the line touches a bridge) ----
def chunk_line(P, y, br, cls, flags):
    """split a resampled line into runs by tile of segment midpoint; each run carries one ghost vertex on each open side so the
    ribbon tangent at the shared vertex is identical in both tiles (no wedge gaps): flags bit2 = ghost first, bit3 = ghost last."""
    n = len(P)
    if n < 2: return
    def mk(a, b): return tk((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    ck = mk(P[0], P[1]); s0 = 0
    def out(ck, a, b):   # real points a..b-1 (inclusive a, exclusive b)
        g0 = a > 0; g1 = b < n
        lo, hi = (a - 1 if g0 else a), (b + 1 if g1 else b)
        emit(ck, P[lo:hi], y[lo:hi], br[lo:hi], cls, flags | (4 if g0 else 0) | (8 if g1 else 0))
    for i in range(1, n):
        k = mk(P[i - 1], P[i])
        if k != ck:
            out(ck, s0, i); ck = k; s0 = i - 1
    out(ck, s0, n)
def emit(k, P, y, br, cls, flags):
    if len(P) < 2 or not (TX0 <= k[0] <= TX1 and TZ0 <= k[1] <= TZ1): return
    if not (BB[0] - 50 <= P[0][0] < BB[2] + 50 and BB[1] - 50 <= P[0][1] < BB[3] + 50): return
    tile(*k)['roads'].append((cls, flags | (2 if (br.any() or cls == 20) else 0), P[:, :2].astype('<f4'), y.astype('<f4'), br.astype('u1')))
for (cls, pts, flagged), r in zip(LINES, TRN['lines']):
    if r is None: continue
    chunk_line(r['pts'], r['y'], r['br'], cls, 0)
for r in TRN['rivers']:
    chunk_line(r['pts'], r['y'], np.round((r['hw'] + 0.8) * 10).astype(np.uint8), 20, 0)
for R_, lvl in TRN['ponds']:
    if BB[0] <= R_[0][0] < BB[2] and BB[1] <= R_[0][1] < BB[3]:
        tile(*tk(*R_[0]))['water'].append((R_.astype('<f4'), float(lvl)))
for p in world['lamps']:
    if inbb(*p): tile(*tk(*p))['lamps'].append(p)
for s_ in world['signals']:
    if inbb(*s_[:2]): tile(*tk(*s_[:2]))['signals'].append(s_[:2])
for ty_, h_, P in BL:
    tile(*tk(P[:, 0].mean(), P[:, 1].mean()))['bldgs'].append((ty_, h_, P))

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
    for cls, fl, pts, yv, brv in t['roads']:
        o += struct.pack('<BBH', cls, fl, len(pts)) + pf(pts)
        if fl & 2:
            o += pf(yv) + brv.tobytes() + b'\0' * ((-len(brv)) % 4)
    o += struct.pack('<I', len(t['bldgs']))
    for ty, h, pts in t['bldgs']:
        o += struct.pack('<BBHf', ty, 0, len(pts), h) + pf(pts)
    o += struct.pack('<I', len(t['trees']) // 5) + t['trees']
    o += struct.pack('<I', len(t['itrees']))
    for x, z, m, sc in t['itrees']: o += struct.pack('<ffBB', x, z, m, min(255, sc // 5))
    o += struct.pack('<I', len(t['water']))
    for p, lvl in t['water']: o += struct.pack('<Hf', len(p), lvl) + pf(p)
    o += struct.pack('<I', len(t['lots']))
    for p in t['lots']: o += struct.pack('<H', len(p)) + pf(p)
    o += struct.pack('<I', len(t['lamps'])) + pf(t['lamps'])
    o += struct.pack('<I', len(t['signals'])) + pf(t['signals'])
    g = gzip.compress(bytes(o), 9)
    open(f'{OUT}/tiles/{tx}_{tz}.tile', 'wb').write(g)
    total += len(g); nt_out += 1
print('tiles', nt_out, 'bytes', total)

lms = []; heroes = []
# ---- meta ----
lm = json.load(open(f'{D}/landmarks.json'))
# Real Godot landmarks are streamed independently of terrain. Match builder model selection.
MODEL_IDS = {'unity_park_bridge','unity_park_bridge_west','unity_park_observation_tower','unity_park_playground','unity_park_splash_pad','liberty_bridge', 'peace_center', 'rusty_the_rabbit', 'fluor_field', 'hughes_main_library', 'childrens_museum_upstate', 'upcountry_history_museum', 'greenville_county_museum_of_art', 'sigal_music_museum', 'hyatt_regency', 'hampton_station', 'sirrine_stadium', 'springer_street_tunnel', 'greenville_zoo_gate'}
bounds = json.load(open(f'{D}/landmark_bounds.json'))
for l in lm:
    if l['id'] not in MODEL_IDS or not inbb(l['x'], l['z']): continue
    path = f"res://assets/v2/landmarks/{l['id']}.glb"
    lms.append(dict(id=l['id'], model='lm_' + l['id'], x=l['x'], z=l['z'], h=l.get('heading_deg',0), bounds=bounds.get(path)))

lms.extend(json.load(open(f"{OUT}/native_city_tiles.json")))

lms.extend([
    dict(id='falls_park',model='lm_falls_core',x=falls_lm['x'],z=falls_lm['z'],h=falls_lm['heading_deg'],fixed_y=foy),
    dict(id='falls_district',model='lm_falls_district',x=0,z=0,h=0,fixed_y=0)
])

route = []
src_bench = open(f'{ROOT}/game/debug/bench.gd').read()
import re
for m in re.finditer(r'Vector2\((-?\d+), (-?\d+)\)', src_bench.split('const BACKUP')[0]):
    route.append([int(m.group(1)), int(m.group(2))])
route[0] = [0, 92]
LIBY = [bridge_pts[0][1],bridge_pts[-1][1]]
rng_ = np.random.RandomState(5); ROCKS = []
_g = TER.Grid(Hs, gx0, gz0)
for r_ in TRN['rivers']:
    P_, hw_ = r_['pts'], r_['hw']
    for i_ in range(1, len(P_) - 1, 2):
        x_, z_ = P_[i_]
        if not (-70 < x_ < 100 and 20 < z_ < 135): continue
        tx_, tz_ = P_[i_ + 1] - P_[i_ - 1]; l_ = math.hypot(tx_, tz_) or 1; nx_, nz_ = -tz_ / l_, tx_ / l_
        for k_ in range(rng_.randint(1, 4)):
            off = (rng_.rand() * 2 - 1) * hw_[i_] * 1.1
            px_, pz_ = x_ + nx_ * off, z_ + nz_ * off
            ROCKS.append([round(px_, 2), round(pz_, 2), round(float(_g.at(px_, pz_)[0]), 2), round(0.5 + rng_.rand() ** 2 * 1.9, 2), round(rng_.rand() * 6.28, 2)])
print('falls rocks', len(ROCKS))
for entry in lms:
    if entry['id'] not in ['liberty_bridge','falls_park','falls_district'] and entry['id'] in NATIVE.get('landmarks',{}):
        entry['matrix'] = NATIVE['landmarks'][entry['id']]
json.dump(dict(rocks=ROCKS, liberty=dict(y0=float(LIBY[0]), y1=float(LIBY[-1]),origin_y=foy,angle=bridge_angle), falls_walks=falls_walks, start=[next(l['x'] for l in lm if l['id']=='unity_park')+10,next(l['z'] for l in lm if l['id']=='unity_park')], bbox=BB, tile=T, tx=[TX0, TX1], tz=[TZ0, TZ1], lm_models=lms, native_kits=NATIVE["kits"], native_city=NATIVE["city"], native_barriers=NATIVE.get("barriers",[]), falls_park_rings=[r for park in json.load(open(f"{D}/places.json"))["parks"] if park["name"]=="Falls Park" for r in park["rings"]], heroes=heroes, types=TYPES, aerial=aer, splat=spl_meta, ground_m=meta['ground_m'],
               route=route, landmarks=[dict(id=l['id'], name=l['name'], x=l['x'], z=l['z'], h=l.get('heading_deg', 0)) for l in lm
                                         if inbb(l['x'], l['z'])]),
          open(f'{OUT}/meta.json', 'w'))
