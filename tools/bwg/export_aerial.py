#!/usr/bin/env python3
"""Aerial colour layer for the game world: South Carolina RFA orthoimagery (the Bike Walk Greenville app's satellite
layer), served through Swamp Rabbit Analytics' tile cache, reprojected 1:1 onto the game grid and graded for the art
direction (docs/DESIGN.md: Firewatch / Sable / A Short Hike). Interim until the city's high-quality imagery arrives.

  tiles  https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}    (NOTE y before x; 256 px Web Mercator, maxzoom 20)
  floor  https://api.swamprabbitanalytics.com/tiles/usgs/{z}/{y}/{x}  (USGS, maxzoom 16; used where SC has no tile)
  attribution: "Imagery: SC RFA via Swamp Rabbit Analytics"

Outputs (docs/CHECKPOINT-aerial.md):
  game/data/aerial_8m.png  + .json       zoom 16 (~2 m/px ground) on CANOPY_GRID (8 m, the canopy_8m grid exactly)
  game/data/aerial_2m_core.png + .json   zoom 18 (~0.5 m/px) on the core (downtown, Falls/Unity/Cleveland Parks, the
                                         Village of West Greenville), 2 m, 4:1 aligned with the 8 m grid
  assets-src/aerial/aerial_8m_raw.png, aerial_2m_core_raw.png   the same, ungraded
  assets-src/aerial/tiles/{sc,usgs}/{z}/{y}/{x}.jpg              every tile fetched (gitignored; `.404` = no tile)
  assets-src/aerial/crops/*.png          raw | graded crops for review (Falls Park, Main St, a neighbourhood, Paris Mtn)

Grid convention (same as canopy_8m / heightmap): pixel (i, j) centre = Godot X top_left_x_m + (i + 0.5) * px_m,
Z top_left_z_m + (j + 0.5) * px_m, north row first; Godot X = TM easting, Z = -TM northing (data/geo/frame.json).

    python3 tools/bwg/export_aerial.py            # fetch (cached) + reproject + grade + crops + verify
    python3 tools/bwg/export_aerial.py --grade    # regrade from the raw PNGs only (fast iteration)
    python3 tools/bwg/export_aerial.py --selftest # reprojection self-test only
needs numpy, pyproj, Pillow, opencv-python, scipy
"""
import json, math, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'assets-src' / 'aerial'
TILES = SRC / 'tiles'
DATA = ROOT / 'game' / 'data'
URL = {'sc': 'https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}',
       'usgs': 'https://api.swamprabbitanalytics.com/tiles/usgs/{z}/{y}/{x}'}
ATTRIBUTION = 'Imagery: SC RFA via Swamp Rabbit Analytics'
TM = '+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs'
CANOPY_GRID = (-12492.0, -17492.0, 8.0, 3063, 3562)  # tools/osm/osm_to_world.py: x0, z0 (pixel corner), px, cols, rows
CORE_LL = (34.835, 34.865, -82.425, -82.385)          # lat0, lat1, lon0, lon1
WORKERS = 8  # be polite to the cache
UA = 'SwampRabbitSurfers-aerial/1.0 (+bennett@swamprabbitanalytics.com)'

# Grading (the art direction). OKLab-based; see grade(). The RFA flight is leaf-off (late winter: bare grey-brown
# woods, dormant tan lawns, blue haze), so the grade (1) takes the haze out, (2) boosts chroma, (3) paints the canopy
# summer green from the NLCD canopy raster (canopy_8m, same grid) keeping the imagery's crowns and hill shading, and
# nudges pastures and lawns toward living green, (4) warms the greys, filmic curve, (5) painterly smoothing.
GRADE = {
    'levels_pct': (0.4, 99.8),  # per-channel black / white points (haze removal: blue's black point is the highest)
    'levels_out': (0.03, 0.96),
    'gamma': 1.08,              # after levels: > 1 darkens mids a touch (the stretch lifts them)
    'chroma_gain': 1.5,         # +50 % saturation (OKLab chroma), soft-limited at chroma_knee..chroma_max
    'chroma_knee': 0.11, 'chroma_max': 0.2,
    'green_gain': 1.2,          # extra chroma for yellow-green .. green hues (OKLab h 100..160 deg)
    'green_hue_pull_deg': 10.0, # olive / straw (h ~ 75..115) nudged toward green
    'summer': {                 # NLCD class -> (target sRGB, max weight): canopy weight = smoothstep(canopy %, 15, 70)
        'canopy_edges': (15, 70),
        'deciduous': ('#587F38', 0.8), 'evergreen': ('#335A40', 0.8), 'mixed': ('#4B7239', 0.8),
        'shrub': ('#728540', 0.55), 'pasture': ('#9FA25A', 0.45), 'lawn': ('#869C4C', 0.42),
        'water': ('#4E8C8E', 0.75),  # NLCD open water + world.json water / Reedy: flat teal (lakes read black)
        'park_lawn': 0.6,        # world.json parks: dormant turf (even pale, low-chroma sod) -> lawn green
        'crown_texture': (0.015, 0.05),  # 2 m only: canopy paint follows textured (crown) pixels, not roofs / roads
        'crown_floor': 0.35,
        'L_keep': 0.3,         # 0 = target lightness, 1 = the imagery's (crowns, hill shading kept by ratio)
        'protect_bright_L': (0.66, 0.8),  # roofs / concrete / roads under partial canopy stay themselves
    },
    'neutralise': 0.035,        # greys (OKLab C below this) are balanced to neutral first, then warmed on purpose
    'green_min_chroma': 0.035,  # the hue pull / green gain only acts on real colour, never on the greys
    'warm_grey': (0.005, 0.016),# (a, b) added to near-neutral pixels (asphalt, roofs, concrete): warm, not orange
    'warm_grey_chroma': 0.035,  # pixels below this chroma get the full warm offset (smooth falloff)
    'shadow_lift': 0.16,        # filmic toe: shadows lifted (baked building / tree shadows read as colour, not black)
    'contrast': 1.1,            # filmic mid slope
    'shoulder': 0.86,           # highlights compress above this L (white roofs / concrete never clip)
    'shadow_cool': (-0.006, -0.014),  # shadows lean teal / blue (Firewatch), highlights warm
    'highlight_warm': (0.002, 0.014),  # cream, not pink, on white roofs
    'bilateral': {'8': (5, 0.06, 1.5), '2': (9, 0.06, 3.0)},  # px_m -> (d, sigma colour in OKLab units, sigma space px)
    'bilateral_passes': 2,
    'meanshift': {'8': None, '2': (3, 12)},  # (spatial radius px, colour radius /255): painterly flats on the core
    'posterize_L': 24, 'posterize_ab': 0.016, 'posterize_mix': 0.45,  # soft posterisation
}

CLASS_KIND = {11: 'water', 41: 'deciduous', 42: 'evergreen', 43: 'mixed', 90: 'mixed', 52: 'shrub', 81: 'pasture', 71: 'pasture',
              82: 'pasture', 21: 'lawn', 22: 'lawn', 23: 'lawn', 24: 'lawn', 95: 'pasture'}


def world_masks(grid):
    """(park, water) float32 masks on `grid` from game/data/world.json (parks rings; water rings + the Reedy line,
    12 m wide), soft-edged. None when world.json is missing."""
    import cv2
    p = DATA / 'world.json'
    if not p.exists():
        return None
    w = json.load(open(p))
    x0, z0, px, cols, rows = grid
    S = 8  # 3-bit subpixel
    def pts(ring):
        a = np.asarray(ring, float)
        return (np.stack([(a[:, 0] - x0) / px - 0.5, (a[:, 1] - z0) / px - 0.5], 1) * S).round().astype(np.int32)
    park = np.zeros((rows, cols), np.uint8)
    water = np.zeros((rows, cols), np.uint8)
    cv2.fillPoly(park, [pts(r) for r in w.get('parks', []) if len(r) >= 3], 255, cv2.LINE_AA, shift=3)
    cv2.fillPoly(water, [pts(r) for r in w.get('water', []) if len(r) >= 3], 255, cv2.LINE_AA, shift=3)
    cv2.polylines(water, [pts(l) for l in w.get('river', []) if len(l) >= 2], False, 255, max(1, int(round(12 / px))), cv2.LINE_AA, shift=3)
    k = max(1.0, 4.0 / px)
    return (cv2.GaussianBlur(park.astype(np.float32) / 255, (0, 0), k * 0.5),
            cv2.GaussianBlur(water.astype(np.float32) / 255, (0, 0), k * 0.25))


def canopy_on(grid):
    """(canopy % float32, NLCD class uint8) from game/data/canopy_8m on `grid` (the 8 m grid itself, or a 2 m grid
    aligned 4:1 with it). None when the raster is missing."""
    import zlib, cv2
    m = DATA / 'canopy_8m.json'
    if not m.exists():
        return None
    meta = json.load(open(m))
    a = np.frombuffer(zlib.decompress((DATA / 'canopy_8m.bin').read_bytes()), np.uint8).reshape(meta['rows'], meta['cols'], 2)
    x0, z0, px, cols, rows = grid
    f = int(round(meta['px_m'] / px))
    c0 = int(round((x0 - meta['top_left_x_m']) / meta['px_m']))
    r0 = int(round((z0 - meta['top_left_z_m']) / meta['px_m']))
    sub = a[r0:r0 + -(-rows // f), c0:c0 + -(-cols // f)]
    can = sub[..., 0].astype(np.float32)
    cls = sub[..., 1]
    if f > 1:
        can = cv2.resize(can, (can.shape[1] * f, can.shape[0] * f), interpolation=cv2.INTER_LINEAR)
        cls = np.repeat(np.repeat(cls, f, 0), f, 1)
    return can[:rows, :cols], cls[:rows, :cols]


# ------------------------------------------------------------------ projection ---------------------------------------

_T = {}
def tm_to_ll(x, z):
    """Godot (x, z) -> (lon, lat) WGS84."""
    if 'inv' not in _T:
        from pyproj import Transformer
        _T['inv'] = Transformer.from_crs(TM, 'EPSG:4326', always_xy=True)
    return _T['inv'].transform(np.asarray(x, float), -np.asarray(z, float))


def ll_to_tm(lon, lat):
    if 'fwd' not in _T:
        from pyproj import Transformer
        _T['fwd'] = Transformer.from_crs('EPSG:4326', TM, always_xy=True)
    e, n = _T['fwd'].transform(np.asarray(lon, float), np.asarray(lat, float))
    return e, -n


def merc_px(lon, lat, z):
    """Global Web Mercator pixel coordinates at zoom z (continuous, pixel edges at integers: tile tx covers
    [tx * 256, tx * 256 + 256), the centre of its pixel c is tx * 256 + c + 0.5)."""
    n = 256.0 * (1 << z)
    lat = np.radians(np.asarray(lat, float))
    return (np.asarray(lon, float) + 180.0) / 360.0 * n, (1.0 - np.arcsinh(np.tan(lat)) / math.pi) / 2.0 * n


def merc_m_per_px(lat, z):
    return 2 * math.pi * 6378137.0 * math.cos(math.radians(lat)) / (256.0 * (1 << z))


class GridMap:
    """Mercator pixel coordinates of any Godot (x, z) inside a grid's box: exact pyproj on a 64 m lattice, bicubic
    spline between (the TM -> Mercator map is smooth: the self-test bounds the spline error)."""
    def __init__(self, x0, z0, x1, z1, zoom, step=64.0):
        from scipy.interpolate import RectBivariateSpline
        xs = np.arange(x0 - 2 * step, x1 + 3 * step, step)
        zs = np.arange(z0 - 2 * step, z1 + 3 * step, step)
        X, Z = np.meshgrid(xs, zs)
        lon, lat = tm_to_ll(X, Z)
        gx, gy = merc_px(lon, lat, zoom)
        self.sx = RectBivariateSpline(zs, xs, gx, kx=3, ky=3)
        self.sy = RectBivariateSpline(zs, xs, gy, kx=3, ky=3)
        self.zoom = zoom

    def grid(self, zs, xs):  # 1-D z (rows) and x (cols) -> (gx, gy) [len(zs), len(xs)]
        return self.sx(zs, xs, grid=True), self.sy(zs, xs, grid=True)

    def points(self, x, z):
        return self.sx(z, x, grid=False), self.sy(z, x, grid=False)


def core_grid():
    """The 2 m core grid: the CORE_LL box in the game frame, snapped outward to the 8 m grid's pixel corners."""
    la0, la1, lo0, lo1 = CORE_LL
    t = np.linspace(0, 1, 21)
    lons = np.concatenate([lo0 + (lo1 - lo0) * t, lo0 + (lo1 - lo0) * t, np.full(21, lo0), np.full(21, lo1)])
    lats = np.concatenate([np.full(21, la0), np.full(21, la1), la0 + (la1 - la0) * t, la0 + (la1 - la0) * t])
    x, z = ll_to_tm(lons, lats)
    gx0, gz0, gpx = CANOPY_GRID[:3]
    x0 = gx0 + math.floor((x.min() - gx0) / gpx) * gpx
    x1 = gx0 + math.ceil((x.max() - gx0) / gpx) * gpx
    z0 = gz0 + math.floor((z.min() - gz0) / gpx) * gpx
    z1 = gz0 + math.ceil((z.max() - gz0) / gpx) * gpx
    return (x0, z0, 2.0, int(round((x1 - x0) / 2.0)), int(round((z1 - z0) / 2.0)))


def grid_tiles(grid, zoom):
    x0, z0, px, cols, rows = grid
    x1, z1 = x0 + cols * px, z0 + rows * px
    t = np.linspace(0, 1, 101)
    xs = np.concatenate([x0 + (x1 - x0) * t, x0 + (x1 - x0) * t, np.full(101, x0), np.full(101, x1)])
    zs = np.concatenate([np.full(101, z0), np.full(101, z1), z0 + (z1 - z0) * t, z0 + (z1 - z0) * t])
    gx, gy = merc_px(*tm_to_ll(xs, zs), zoom)
    return int(gx.min() // 256) - 1, int(gx.max() // 256) + 1, int(gy.min() // 256) - 1, int(gy.max() // 256) + 1


# ------------------------------------------------------------------ tiles --------------------------------------------

def _tile_path(src, z, x, y):
    return TILES / src / str(z) / str(y) / f'{x}.jpg'


def fetch_tile(src, z, x, y):
    """Cached fetch. Returns 'cache' | 'fetched' | 'missing' (404, remembered as .404) | 'failed'."""
    p = _tile_path(src, z, x, y)
    miss = p.with_suffix('.404')
    if p.exists() and p.stat().st_size > 0:
        return 'cache'
    if miss.exists():
        return 'missing'
    p.parent.mkdir(parents=True, exist_ok=True)
    url = URL[src].format(z=z, x=x, y=y)
    for attempt in range(6):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                body = r.read()
            if body[:2] != b'\xff\xd8' and body[:4] != b'\x89PNG':
                raise ValueError('not an image')
            tmp = p.with_suffix('.part')
            tmp.write_bytes(body)
            tmp.rename(p)
            return 'fetched'
        except urllib.error.HTTPError as e:
            if e.code == 404:
                miss.write_text(url)
                return 'missing'
            if e.code not in (429, 500, 502, 503, 504):
                return 'failed'
        except Exception:
            pass
        time.sleep(min(30.0, 0.5 * 2 ** attempt))
    return 'failed'


def fetch_all(jobs, label, quiet=False):
    stats = {}
    t0 = time.time()
    with ThreadPoolExecutor(WORKERS) as ex:
        for i, r in enumerate(ex.map(lambda j: fetch_tile(*j), jobs)):
            stats[r] = stats.get(r, 0) + 1
            if (i + 1) % 500 == 0:
                print(f'  {label}: {i + 1}/{len(jobs)} {stats} {time.time() - t0:.0f} s', flush=True)
    if not quiet:
        print(f'  {label}: {len(jobs)} tiles {stats} {time.time() - t0:.0f} s', flush=True)
    return stats


def _decode(p):
    from PIL import Image
    return np.asarray(Image.open(p).convert('RGB'))


def mosaic(zoom, tx0, tx1, ty0, ty1, floor_zoom=None):
    """uint8 [H, W, 3] mosaic of tiles tx0..tx1, ty0..ty1 and a valid mask. SC first; the USGS floor where SC has no
    tile (at this zoom if <= 16, else the USGS z16 tile upsampled)."""
    import cv2
    W, H = (tx1 - tx0 + 1) * 256, (ty1 - ty0 + 1) * 256
    img = np.zeros((H, W, 3), np.uint8)
    ok = np.zeros((H, W), bool)
    counts = {'sc': 0, 'usgs': 0, 'none': 0}
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            sl = np.s_[(ty - ty0) * 256:(ty - ty0 + 1) * 256, (tx - tx0) * 256:(tx - tx0 + 1) * 256]
            p = _tile_path('sc', zoom, tx, ty)
            a = None
            if p.exists():
                try:
                    a = _decode(p)
                    counts['sc'] += 1
                except Exception:
                    a = None
            if a is None:
                fz = min(zoom, 16)
                f = 1 << (zoom - fz)
                q = _tile_path('usgs', fz, tx // f, ty // f)
                if not q.exists() and not q.with_suffix('.404').exists():
                    fetch_tile('usgs', fz, tx // f, ty // f)
                if q.exists():
                    u = _decode(q)
                    if f > 1:
                        s = 256 // f
                        u = cv2.resize(u[(ty % f) * s:(ty % f + 1) * s, (tx % f) * s:(tx % f + 1) * s], (256, 256), interpolation=cv2.INTER_CUBIC)
                    a = u
                    counts['usgs'] += 1
                else:
                    counts['none'] += 1
                    continue
            img[sl] = a
            ok[sl] = True
    return img, ok, counts


def reproject(grid, zoom, ss=4, quiet=False):
    """RGB [rows, cols, 3] float32 0..1 on `grid` from the zoom-`zoom` mosaic: every output pixel is the area mean of
    ss x ss bilinear samples (source ~ output / 4 m, so this is a proper downsample, not a point sample)."""
    import cv2
    x0, z0, px, cols, rows = grid
    tx0, tx1, ty0, ty1 = grid_tiles(grid, zoom)
    jobs = [('sc', zoom, tx, ty) for ty in range(ty0, ty1 + 1) for tx in range(tx0, tx1 + 1)]
    st = fetch_all(jobs, f'sc z{zoom}', quiet)
    img, ok, counts = mosaic(zoom, tx0, tx1, ty0, ty1)
    if not quiet:
        print(f'  mosaic z{zoom}: {img.shape[1]}x{img.shape[0]} px, tiles {counts}', flush=True)
    gm = GridMap(x0, z0, x0 + cols * px, z0 + rows * px, zoom)
    xs = x0 + (np.arange(cols * ss) + 0.5) * px / ss
    out = np.zeros((rows, cols, 3), np.float32)
    valid = np.zeros((rows, cols), np.float32)
    okf = ok.astype(np.float32)
    src = img.astype(np.float32) / 255.0
    strip = max(1, 4096 // ss)  # output rows per strip
    for r0 in range(0, rows, strip):
        r1 = min(rows, r0 + strip)
        zs = z0 + (np.arange(r0 * ss, r1 * ss) + 0.5) * px / ss
        gx, gy = gm.grid(zs, xs)
        mu = (gx - tx0 * 256 - 0.5).astype(np.float32)  # array index (pixel centres at integers)
        mv = (gy - ty0 * 256 - 0.5).astype(np.float32)
        s = cv2.remap(src, mu, mv, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        m = cv2.remap(okf, mu, mv, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
        out[r0:r1] = cv2.resize(s, (cols, r1 - r0), interpolation=cv2.INTER_AREA)
        valid[r0:r1] = cv2.resize(m, (cols, r1 - r0), interpolation=cv2.INTER_AREA)
    info = {'zoom': zoom, 'tiles_x': [tx0, tx1], 'tiles_y': [ty0, ty1], 'tiles_requested': len(jobs), 'fetch': st,
            'mosaic': counts, 'src_ground_m_per_px': round(merc_m_per_px(34.85, zoom), 3), 'supersample': ss,
            'valid_pct': round(float((valid > 0.5).mean()) * 100, 3)}
    return out, valid, info


# ------------------------------------------------------------------ grading ------------------------------------------

def srgb_to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


_M1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929], [0.2119034982, 0.6806995451, 0.1073969566],
                [0.0883024619, 0.2817188376, 0.6299787005]], np.float32)
_M2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468], [1.9779984951, -2.4285922050, 0.4505937099],
                [0.0259040371, 0.7827717662, -0.8086757660]], np.float32)


def rgb_to_oklab(rgb):
    lms = np.cbrt(np.maximum(srgb_to_lin(rgb) @ _M1.T, 0.0))
    return lms @ _M2.T


def oklab_to_rgb(lab):
    lms = (lab @ np.linalg.inv(_M2).T.astype(np.float32)) ** 3
    return lin_to_srgb(lms @ np.linalg.inv(_M1).T.astype(np.float32))


def _smooth(x, e0, e1):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def filmic_L(L, g):
    """Toe lift + mid contrast around 0.55 + soft shoulder: monotone, 0 -> ~shadow_lift, 1 -> < 1."""
    m = 0.55
    y = m + (L - m) * g['contrast']
    y = y + g['shadow_lift'] * (1 - _smooth(L, 0.0, 0.5))
    s = g['shoulder']
    over = np.maximum(y - s, 0.0)
    y = np.where(y > s, s + (1 - s) * (1 - np.exp(-over / (1 - s))), y)
    return np.clip(y, 0.0, 0.985)


def _hex_lab(h):
    c = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255.0
    return rgb_to_oklab(c[None, None])[0, 0]


def levels(rgb, g=GRADE):
    lo, hi = np.percentile(rgb[::4, ::4].reshape(-1, 3), g['levels_pct'], axis=0)
    o0, o1 = g['levels_out']
    out = np.clip((rgb - lo) / np.maximum(hi - lo, 1e-3), 0, 1)
    return (o0 + (o1 - o0) * out ** g['gamma']).astype(np.float32), {'black': lo.round(4).tolist(), 'white': hi.round(4).tolist()}


def grade(rgb, px_m, canopy=None, masks=None, g=GRADE):
    """rgb float32 0..1 -> graded float32 0..1. canopy = canopy_on(grid) (summer canopy paint) or None."""
    import cv2
    rgb, lv = levels(rgb, g)
    lab = rgb_to_oklab(rgb.astype(np.float32))
    L, a, b = lab[..., 0], lab[..., 1], lab[..., 2]
    C = np.hypot(a, b)
    grey = (C < g['neutralise']) & (L > 0.2) & (L < 0.9)
    a = a - float(a[grey].mean()); b = b - float(b[grey].mean())  # the flight's cast (blue haze / levels) out
    C = np.hypot(a, b)
    h = np.degrees(np.arctan2(b, a)) % 360
    real = _smooth(C, g['green_min_chroma'] * 0.6, g['green_min_chroma'] * 1.4)
    gw = _smooth(h, 90, 110) * (1 - _smooth(h, 155, 175)) * real
    pull = _smooth(h, 60, 78) * (1 - _smooth(h, 112, 128)) * real
    h2 = h + g['green_hue_pull_deg'] * pull
    Cg = C * g['chroma_gain'] * (1 + (g['green_gain'] - 1) * gw)
    k, cm = g['chroma_knee'], g['chroma_max']
    Cg = np.where(Cg > k, k + (cm - k) * np.tanh((Cg - k) / (cm - k)), Cg)
    a2, b2 = Cg * np.cos(np.radians(h2)), Cg * np.sin(np.radians(h2))
    L1 = L.copy()
    if canopy is not None:  # summer: paint the leaf-off woods, pastures and lawns
        su = g['summer']
        can, cls = canopy
        wc = _smooth(can, *su['canopy_edges'])
        protect = 1 - _smooth(L, *su['protect_bright_L'])
        grass = _smooth(h, 55, 68) * (1 - _smooth(h, 120, 140)) * _smooth(C, 0.025, 0.05)
        ta = np.zeros_like(L); tb = np.zeros_like(L); tl = np.zeros_like(L); w = np.zeros_like(L)
        if px_m < 4:  # the 30 m NLCD footprint is soft at 2 m: follow the crowns the imagery shows
            sd = cv2.GaussianBlur(L * L, (5, 5), 0) - cv2.GaussianBlur(L, (5, 5), 0) ** 2
            tex = _smooth(np.sqrt(np.maximum(sd, 0)), *su['crown_texture'])
            wc = wc * (su['crown_floor'] + (1 - su['crown_floor']) * tex)
        for kind in ('deciduous', 'evergreen', 'mixed', 'shrub', 'pasture', 'lawn', 'water'):
            col, wmax = su[kind]
            t = _hex_lab(col)
            sel = np.isin(cls, [c for c, k_ in CLASS_KIND.items() if k_ == kind])
            if kind in ('deciduous', 'evergreen', 'mixed'):
                ww = wc * wmax
            elif kind == 'water':
                ww = np.full_like(L, wmax)
            else:  # open land: only dormant grass (warm straw / olive with real colour) turns green; asphalt,
                # roofs, bare dirt and infields stay themselves. Trees in it get the deciduous paint by canopy %.
                ww = (1 - wc) * wmax * grass
            ta = np.where(sel, t[1], ta); tb = np.where(sel, t[2], tb); tl = np.where(sel, t[0], tl)
            w = np.where(sel, ww, w)
        # canopy inside open / developed classes (street trees, yards): deciduous
        t = _hex_lab(su['deciduous'][0])
        open_ = np.isin(cls, [c for c, k_ in CLASS_KIND.items() if k_ in ('shrub', 'pasture', 'lawn')])
        wt = np.where(open_, wc * su['deciduous'][1] * 0.9, 0)
        tot = w + wt + 1e-6
        ta = (ta * w + t[1] * wt) / tot; tb = (tb * w + t[2] * wt) / tot; tl = (tl * w + t[0] * wt) / tot
        if masks is not None:
            park, wat = masks
            tl_ = _hex_lab(su['lawn'][0])
            turf = park * (1 - wc) * su['park_lawn'] * _smooth(h, 35, 55) * (1 - _smooth(h, 130, 150)) * _smooth(C, 0.004, 0.02)
            tw = _hex_lab(su['water'][0])
            ww = wat * su['water'][1]
            for tv, wv in ((tl_, turf), (tw, ww)):
                sel = wv > w
                ta = np.where(sel, tv[1], ta); tb = np.where(sel, tv[2], tb); tl = np.where(sel, tv[0], tl)
                w = np.where(sel, wv, w)
            cls = np.where(wat > 0.5, 11, cls)
        w = np.clip(w + wt, 0, 0.9) * np.where(cls == 11, 1.0, protect)
        a2 = a2 + (ta - a2) * w
        b2 = b2 + (tb - b2) * w
        ref = float(np.median(L[wc > 0.8])) if (wc > 0.8).any() else 0.5
        Lt = tl * np.clip(L / ref, 0.6, 1.35) ** su['L_keep']  # the imagery's relative shading around the target lightness
        L1 = L + (Lt - L) * w
    # warm the near-neutrals (asphalt, roofs, concrete) and split-tone shadows cool / highlights warm
    neutral = 1 - _smooth(np.hypot(a2, b2), 0.0, g['warm_grey_chroma'])
    neutral *= _smooth(L1, 0.15, 0.4)  # not the deep shadows
    a2 = a2 + g['warm_grey'][0] * neutral
    b2 = b2 + g['warm_grey'][1] * neutral
    sh = 1 - _smooth(L1, 0.2, 0.5)
    hi = _smooth(L1, 0.55, 0.9)
    a2 = a2 + g['shadow_cool'][0] * sh + g['highlight_warm'][0] * hi
    b2 = b2 + g['shadow_cool'][1] * sh + g['highlight_warm'][1] * hi
    L = L1
    L2 = filmic_L(L, g)
    lab = np.dstack([L2, a2, b2]).astype(np.float32)
    # painterly: edge-preserving smoothing in OKLab (L scaled so sigma is in L units), then soft posterisation
    key = str(int(px_m))
    d, sc, ss = g['bilateral'][key]
    for _ in range(g['bilateral_passes']):
        lab = cv2.bilateralFilter(lab, d, sc, ss)
    ms = g['meanshift'].get(key)
    if ms:
        u8 = (np.clip(oklab_to_rgb(lab), 0, 1) * 255 + 0.5).astype(np.uint8)
        u8 = cv2.pyrMeanShiftFiltering(u8, ms[0], ms[1])
        lab = 0.5 * lab + 0.5 * rgb_to_oklab(u8.astype(np.float32) / 255.0)
    n, qab, mix = g['posterize_L'], g['posterize_ab'], g['posterize_mix']
    q = lab.copy()
    q[..., 0] = np.round(lab[..., 0] * n) / n
    q[..., 1:] = np.round(lab[..., 1:] / qab) * qab
    lab = lab * (1 - mix) + q * mix
    return np.clip(oklab_to_rgb(lab), 0.0, 1.0).astype(np.float32)


# ------------------------------------------------------------------ io -----------------------------------------------

def save_png(path, rgb):
    from PIL import Image
    a = (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8) if rgb.dtype != np.uint8 else rgb
    Image.fromarray(a, 'RGB').save(path, optimize=True, compress_level=9)
    return path.stat().st_size


def load_png(path):
    from PIL import Image
    return np.asarray(Image.open(path).convert('RGB')).astype(np.float32) / 255.0


def sidecar(name, grid, info, size, graded):
    x0, z0, px, cols, rows = grid
    return {
        'file': f'res://data/{name}.png',
        'format': 'PNG RGB8 (sRGB), north row first; pixel (i, j) centre = top_left + (i + 0.5, j + 0.5) * px_m; Godot Image.FORMAT_RGB8',
        'top_left_x_m': x0, 'top_left_z_m': z0, 'px_m': px, 'cols': cols, 'rows': rows, 'bytes': cols * rows * 3,
        'png_bytes': int(size),
        'source': 'South Carolina RFA orthoimagery via https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x} (Web Mercator, '
                  'USGS floor at /tiles/usgs where SC has no tile); reprojected by tools/bwg/export_aerial.py',
        'attribution': ATTRIBUTION,
        'graded': graded,
        'ungraded': f'assets-src/aerial/{name}_raw.png',
        'imagery': info,
        'grading': {k: v for k, v in GRADE.items()} if graded else None,
    }


# ------------------------------------------------------------------ verification -------------------------------------

# low-rise intersections (tall downtown buildings lean in a non-true ortho, so they are not a registration test)
PAIRS = [('MULBERRY ST', 'PINCKNEY ST'), ('BEECH ST', 'COOK ST'), ('BRIAR ST', 'WAKEFIELD ST'),
         ('DUNBAR ST', 'GREEN AVE'), ('KING ST', 'PINE ST')]
# Read by eye on assets-src/aerial/crops/verify_*.png (8 px/m, 5 m grid): distance from each county centreline to the
# middle of its paved band in the imagery, worst of the two streets, m (reading precision ~ +-0.5 m). 2026-09-26.
# An automated cross-profile symmetry measure was tried and rejected: yards, parked cars and shade made it swing
# 0.75..7.7 m on the same crops that read ~1 m by eye.
EYE_OFFSETS_M = {'MULBERRY ST & PINCKNEY ST': 1.5, 'BEECH ST & COOK ST': 1.0, 'BRIAR ST & WAKEFIELD ST': 1.0,
                 'DUNBAR ST & GREEN AVE': 1.0, 'KING ST & PINE ST': 1.0}


def intersections(max_n=5):
    """(name, lon, lat) where two named county centrelines share a vertex (first shared vertex per pair)."""
    d = json.load(open(ROOT / 'data' / 'geo' / 'streets.geojson'))
    by = {}
    for f in d['features']:
        nm = f['properties'].get('name')
        g = f['geometry']
        lines = [g['coordinates']] if g['type'] == 'LineString' else g['coordinates']
        for ln in lines:
            by.setdefault(nm, set()).update((round(p[0], 6), round(p[1], 6)) for p in ln)
    out = []
    la0, la1, lo0, lo1 = CORE_LL
    for a, b in PAIRS:
        common = sorted(p for p in by.get(a, set()) & by.get(b, set()) if lo0 < p[0] < lo1 and la0 < p[1] < la1)
        if common:
            out.append((f'{a} & {b}', common[0][0], common[0][1]))
        if len(out) >= max_n:
            break
    return out


def selftest():
    """Reprojection self-test: (1) the Mercator formula vs pyproj EPSG:3857; (2) the spline GridMap vs exact pyproj at
    intersections and random points; (3) the grid's pixel-centre round trip; errors in metres."""
    from pyproj import Transformer
    res = {}
    pts = intersections()
    lon = np.array([p[1] for p in pts]); lat = np.array([p[2] for p in pts])
    # (1) our Web Mercator pixel formula vs pyproj EPSG:3857 metres
    t = Transformer.from_crs('EPSG:4326', 'EPSG:3857', always_xy=True)
    mx, my = t.transform(lon, lat)
    for z in (16, 18):
        gx, gy = merc_px(lon, lat, z)
        R = 2 * math.pi * 6378137.0
        ex = (gx / (256 * 2 ** z) * R - R / 2) - mx
        ey = (R / 2 - gy / (256 * 2 ** z) * R) - my
        res[f'merc_formula_vs_epsg3857_z{z}_m'] = float(np.max(np.hypot(ex, ey)))
    # (2) spline vs exact, in ground metres
    wg, cg = CANOPY_GRID, core_grid()
    for label, grid, z in (('world_z16', wg, 16), ('core_z18', cg, 18)):
        x0, z0, px, cols, rows = grid
        gm = GridMap(x0, z0, x0 + cols * px, z0 + rows * px, z)
        rng = np.random.default_rng(1)
        X = np.concatenate([ll_to_tm(lon, lat)[0], rng.uniform(x0, x0 + cols * px, 2000)])
        Z = np.concatenate([ll_to_tm(lon, lat)[1], rng.uniform(z0, z0 + rows * px, 2000)])
        sx, sy = gm.points(X, Z)
        ex_, ey_ = merc_px(*tm_to_ll(X, Z), z)
        mpp = merc_m_per_px(34.85, z)
        res[f'spline_vs_exact_{label}_max_m'] = float(np.max(np.hypot(sx - ex_, sy - ey_)) * mpp)
    # (3) lat/lon -> game XZ -> (our grid pixel, continuous) -> back: the georeference is self-consistent
    x, zz = ll_to_tm(lon, lat)
    for label, grid in (('world', wg), ('core', cg)):
        x0, z0, px = grid[:3]
        u, v = (x - x0) / px - 0.5, (zz - z0) / px - 0.5  # continuous pixel index (centre at integers)
        lo2, la2 = tm_to_ll(x0 + (u + 0.5) * px, z0 + (v + 0.5) * px)
        e2, n2 = ll_to_tm(lo2, la2)
        res[f'roundtrip_{label}_max_m'] = float(np.max(np.hypot(e2 - x, n2 - zz)))
    res['intersections'] = [{'name': p[0], 'lon': p[1], 'lat': p[2], 'x': round(float(a), 2), 'z': round(float(b), 2)}
                            for p, a, b in zip(pts, x, zz)]
    ok = all(v < 0.05 for k, v in res.items() if k.endswith('_m'))
    print(json.dumps(res, indent=1))
    print('selftest', 'PASS' if ok else 'FAIL')
    return res, ok


def _street_lines(name):
    d = _street_lines.__dict__.setdefault('d', None) or json.load(open(ROOT / 'data' / 'geo' / 'streets.geojson'))
    _street_lines.d = d
    out = []
    for f in d['features']:
        if f['properties'].get('name') == name:
            g = f['geometry']
            out += [g['coordinates']] if g['type'] == 'LineString' else g['coordinates']
    return out


def verify_registration():
    """Imagery vs county centrelines: per intersection a 50 m crop through the same reprojection as the rasters, on a
    0.125 m grid from the zoom-18 tiles, with the centrelines drawn (magenta) and a 5 m grid:
    assets-src/aerial/crops/verify_<n>.png. Readings are EYE_OFFSETS_M."""
    import cv2
    from PIL import Image
    out = []
    for k, (nm, lon, lat) in enumerate(intersections()):
        x, z = map(float, ll_to_tm(lon, lat))
        half, px = 25.0, 0.125
        grid = (x - half, z - half, px, int(2 * half / px), int(2 * half / px))
        img, _, _ = reproject(grid, 18, ss=1, quiet=True)
        big = (img * 255).astype(np.uint8).copy()
        for i in range(0, big.shape[0], 40):
            big[:, i] = (big[:, i] * 0.5 + 120).astype(np.uint8)
            big[i, :] = (big[i, :] * 0.5 + 120).astype(np.uint8)
        for s in nm.split(' & '):
            for ln in _street_lines(s):
                ln = np.asarray(ln)
                X, Z = ll_to_tm(ln[:, 0], ln[:, 1])
                pts = np.stack([(X - grid[0]) / px * 8, (Z - grid[1]) / px * 8], 1).round().astype(np.int32)
                cv2.polylines(big, [pts], False, (255, 0, 255), 1, cv2.LINE_AA, shift=3)
        Image.fromarray(big).save(SRC / 'crops' / f'verify_{k + 1}.png')
        out.append({'name': nm, 'lon': lon, 'lat': lat, 'x': round(x, 1), 'z': round(z, 1), 'crop': f'assets-src/aerial/crops/verify_{k + 1}.png',
                    'offset_by_eye_m': EYE_OFFSETS_M.get(nm)})
    return out


# ------------------------------------------------------------------ crops --------------------------------------------

CROPS = {  # name: (grid 'world' | 'core', centre x, z, half size m)
    'falls_park': ('core', -60.0, 60.0, 260.0),
    'main_st': ('core', -40.0, -900.0, 300.0),
    'village_west_greenville': ('core', -1830.0, -390.0, 300.0),
    'neighbourhood_north_main': ('core', 560.0, -1650.0, 300.0),
    'cleveland_park': ('core', 1150.0, 400.0, 400.0),
    'unity_park': ('core', -850.0, -500.0, 350.0),
    'neighbourhood_west_end': ('core', -1250.0, 150.0, 350.0),
    'paris_mountain': ('world', 1000.0, -10700.0, 3200.0),
    'downtown_world': ('world', 0.0, -500.0, 3000.0),
}


def write_crops(raw, graded, grid, which, scale=None):
    from PIL import Image
    (SRC / 'crops').mkdir(parents=True, exist_ok=True)
    x0, z0, px = grid[:3]
    for name, (g, cx, cz, half) in CROPS.items():
        if g != which:
            continue
        n = int(2 * half / px)
        c0 = min(max(0, int((cx - half - x0) / px)), raw.shape[1] - n)
        r0 = min(max(0, int((cz - half - z0) / px)), raw.shape[0] - n)
        a = (np.clip(raw[r0:r0 + n, c0:c0 + n], 0, 1) * 255).astype(np.uint8)
        b = (np.clip(graded[r0:r0 + n, c0:c0 + n], 0, 1) * 255).astype(np.uint8)
        im = np.concatenate([a, np.full((n, 6, 3), 255, np.uint8), b], 1)
        s = scale or max(1, 700 // n)
        Image.fromarray(im).resize((im.shape[1] * s, im.shape[0] * s), Image.NEAREST).save(SRC / 'crops' / f'{name}.png')


# ------------------------------------------------------------------ main ---------------------------------------------

def main():
    args = sys.argv[1:]
    SRC.mkdir(parents=True, exist_ok=True)
    (SRC / 'crops').mkdir(exist_ok=True)
    if '--selftest' in args:
        return 0 if selftest()[1] else 1
    st, ok = selftest()
    cg = core_grid()
    jobs = {'aerial_8m': (CANOPY_GRID, 16, 'world'), 'aerial_2m_core': (cg, 18, 'core')}
    report = {'selftest': st}
    total = 0
    for name, (grid, zoom, which) in jobs.items():
        rawp = SRC / f'{name}_raw.png'
        infop = SRC / f'{name}_imagery.json'
        if '--grade' in args and rawp.exists():
            raw = load_png(rawp)
            info = json.load(open(infop))
        else:
            print(f'{name}: grid {grid}, zoom {zoom}', flush=True)
            raw, valid, info = reproject(grid, zoom)
            save_png(rawp, raw)
            json.dump(info, open(infop, 'w'), indent=1)
        t0 = time.time()
        g = grade(raw, grid[2], canopy_on(grid), world_masks(grid))
        print(f'  graded {name} in {time.time() - t0:.1f} s', flush=True)
        size = save_png(DATA / f'{name}.png', g)
        total += size
        meta = sidecar(name, grid, info, size, True)
        meta['ungraded'] = str(rawp.relative_to(ROOT))
        json.dump(meta, open(DATA / f'{name}.json', 'w'), indent=1)
        write_crops(raw, g, grid, which)
        report[name] = {'png_bytes': size, 'raw_png_bytes': rawp.stat().st_size, 'size': [grid[3], grid[4]], **info}
        if which == 'core':
            report['registration'] = verify_registration()
            meta['registration_vs_county_centrelines'] = report['registration']
            json.dump(meta, open(DATA / f'{name}.json', 'w'), indent=1)
    report['total_png_bytes'] = total
    json.dump(report, open(SRC / 'report.json', 'w'), indent=1)
    print(json.dumps({k: v for k, v in report.items() if k != 'selftest'}, indent=1))
    return 0


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/ + game/data aerial tiles")  # b36: real data build only with --write (docs/TESTING.md)
    sys.exit(main())
