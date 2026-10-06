#!/usr/bin/env python3
"""Rasterize county."TOP_CONTOUR" (4 ft contours, EPSG:6570 ft) + county."TOP_SPOT_X" spot heights
into data/elevation/heightmap_4m.png (16-bit gray, 4 m/px, north up, local TM frame = the game frame),
plus heightmap_4m.json, srt_profile.json, and data/geo/frame.json.

    python3 tools/bwg/export_elevation.py
"""
import json, math, sys
from pathlib import Path

import numpy as np
import shapely
from PIL import Image
from pyproj import Transformer
from scipy.interpolate import griddata

sys.path.insert(0, str(Path(__file__).parent))
from export_layers import ROOT, W, S, E, N, ro, sa

LAT0, LON0 = 34.84545, -82.40113  # Liberty Bridge
TM = f'+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs'
PX = 4.0
FT = 0.3048
OUT = ROOT / 'data' / 'elevation'
to_tm = Transformer.from_crs('EPSG:4326', TM, always_xy=True)
ft_to_tm = Transformer.from_crs('EPSG:6570', TM, always_xy=True)
tm_to_ll = Transformer.from_crs(TM, 'EPSG:4326', always_xy=True)

# Raster extent: the projected hull of the lat/lon bounds, snapped out to whole pixels.
edge = np.linspace(0, 1, 50)
lons = np.r_[W + (E - W) * edge, np.full(50, E), E - (E - W) * edge, np.full(50, W)]
lats = np.r_[np.full(50, S), S + (N - S) * edge, np.full(50, N), N - (N - S) * edge]
bx, by = to_tm.transform(lons, lats)
x0, x1 = math.floor(bx.min() / PX) * PX, math.ceil(bx.max() / PX) * PX
y0, y1 = math.floor(by.min() / PX) * PX, math.ceil(by.max() / PX) * PX
w, h = int((x1 - x0) / PX), int((y1 - y0) / PX)


def sample(grid, x, y):
    """Nearest-pixel lookup in the TM frame (fine at 4 m)."""
    c = np.clip(((np.asarray(x) - x0) / PX).astype(int), 0, w - 1)
    r = np.clip(((y1 - np.asarray(y)) / PX).astype(int), 0, h - 1)
    return grid[r, c]


def main():
    conn = ro()
    pts, zs = [], []
    # ponytail: 5 latitude bands keep every query bounded; 2 ft simplify is far below the 4 m pixel.
    for i in range(5):
        a, b = S + (N - S) * i / 5 - 0.005, S + (N - S) * (i + 1) / 5 + 0.005
        env = f'ST_Transform(ST_MakeEnvelope({W - 0.005},{a},{E + 0.005},{b},4326), 6570)'
        rows = conn.execute(sa.text(f'''SELECT "ELEVATION" AS z, ST_AsBinary(COALESCE(ST_Simplify(geometry, 2), geometry)) AS g
            FROM county."TOP_CONTOUR" WHERE geometry && {env} AND "ELEVATION" IS NOT NULL AND geometry IS NOT NULL''')).all()
        geoms = shapely.from_wkb([bytes(r.g) for r in rows])
        xy, idx = shapely.get_coordinates(geoms, return_index=True)
        pts.append(xy); zs.append(np.array([r.z for r in rows], float)[idx] * FT)
        print(f'band {i}: {len(rows)} contours, {len(xy)} vertices', flush=True)
    spots = conn.execute(sa.text(f'''SELECT "ELEVATION" AS z, ST_X(g) AS x, ST_Y(g) AS y FROM
        (SELECT "ELEVATION", ST_Transform(geometry, 6570) AS g FROM county."TOP_SPOT_X"
         WHERE geometry && ST_Transform({ENV_PAD}, 3361)) s''')).all()
    print(f'spot heights: {len(spots)}')
    pts.append(np.array([[r.x, r.y] for r in spots], float).reshape(-1, 2))
    zs.append(np.array([r.z for r in spots], float) * FT)
    xy, z = np.vstack(pts), np.concatenate(zs)
    x, y = ft_to_tm.transform(xy[:, 0], xy[:, 1])
    # One sample per 4 m cell (the first); contours are that dense on steep ground anyway.
    cell = np.floor((np.c_[x, y] - [x0, y0]) / PX).astype(np.int64)
    _, keep = np.unique(cell[:, 0] * 1_000_000 + cell[:, 1], return_index=True)
    x, y, z = x[keep], y[keep], z[keep]
    print(f'interpolating {len(z)} samples onto {w}x{h}', flush=True)
    gx, gy = np.meshgrid(x0 + (np.arange(w) + 0.5) * PX, y1 - (np.arange(h) + 0.5) * PX)
    grid = griddata((x, y), z, (gx, gy), method='linear')
    holes = np.isnan(grid)
    if holes.any():
        grid[holes] = griddata((x, y), z, (gx[holes], gy[holes]), method='nearest')
    lo, hi = float(grid.min()), float(grid.max())
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.round((grid - lo) / (hi - lo) * 65535).astype(np.uint16)).save(OUT / 'heightmap_4m.png')
    nw_lon, nw_lat = tm_to_ll.transform(x0, y1)
    (OUT / 'heightmap_4m.json').write_text(json.dumps({
        'min_m': round(lo, 3), 'max_m': round(hi, 3), 'px_m': PX, 'width': w, 'height': h,
        'origin_lat': round(nw_lat, 7), 'origin_lon': round(nw_lon, 7),
        'vertical_scale_m': round(hi - lo, 3),
        'top_left_x_m': x0, 'top_left_z_m': -y1,
        'crs_note': 'Grid is the game frame (data/geo/frame.json: TM at the Liberty Bridge, meters), north up. '
                    'origin_lat/lon = NW corner of the NW pixel. Pixel (col,row) center = Godot '
                    'X = top_left_x_m + (col+0.5)*px_m, Z = top_left_z_m + (row+0.5)*px_m. '
                    'height_m = min_m + v/65535*vertical_scale_m. Terrain3D imports the PNG16 directly: '
                    'use height range [min_m, max_m] (or subtract origin_ground_m to put the bridge at Y=0) and '
                    'place the image top-left at (top_left_x_m, top_left_z_m). Source: county TOP_CONTOUR 4 ft '
                    'contours + TOP_SPOT_X, scipy griddata linear, nearest fill; flat terraces on hilltops.',
    }, indent=1))

    probes = {'liberty_bridge': (LON0, LAT0), 'downtown_main_st_court': (-82.3988, 34.8508)}
    for k, (lo_, la_) in probes.items():
        px, py = to_tm.transform(lo_, la_)
        probes[k] = round(float(sample(grid, px, py)), 1)
    # ponytail: summit = the highest pixel in the world (it is Paris Mountain; lat/lon printed to prove it)
    r, c = np.unravel_index(np.argmax(grid), grid.shape)
    slon, slat = tm_to_ll.transform(x0 + (c + 0.5) * PX, y1 - (r + 0.5) * PX)
    probes['paris_mountain_summit'] = round(float(grid[r, c]), 1)
    probes['summit_at'] = (round(slat, 4), round(slon, 4))
    print(f'min={lo:.1f} max={hi:.1f} mean={grid.mean():.1f} m', {k: v for k, v in probes.items()})

    # SRT profile, Travelers Rest -> downtown. ponytail: SRT.segments Z is all 0 (Google My Maps
    # export), so the centerline is draped on this heightmap; the chain is hardcoded by segment.
    chain = ['City of Travelers Rest | Gold Line', 'Greenville County I Green Line',
             'City of Greenville | Green Line (slow lane)', 'City of Greenville I Green Line']
    segs = json.loads((ROOT / 'data/geo/srt_segments.geojson').read_text())['features']
    line = []
    for name in chain:
        for f in sorted((f for f in segs if f['properties']['name'] == name),
                        key=lambda f: -f['geometry']['coordinates'][0][1]):  # north first
            c = np.array(f['geometry']['coordinates'])[:, :2]
            px, py = to_tm.transform(c[:, 0], c[:, 1])
            c = np.c_[px, py]
            if line:
                end = line[-1][-1]
                if np.hypot(*(c[-1] - end)) < np.hypot(*(c[0] - end)):
                    c = c[::-1]
                if np.hypot(*(c[0] - end)) > 3000:
                    continue  # ponytail: skip the far-away duplicate pieces (e.g. the Cleveland Park Green Line)
            elif c[0, 1] < c[-1, 1]:
                c = c[::-1]
            line.append(c)
    line = np.vstack(line)
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]
    step = np.arange(0, d[-1], 10.0)  # resample every 10 m
    lx, ly = np.interp(step, d, line[:, 0]), np.interp(step, d, line[:, 1])
    ez = sample(grid, lx, ly)
    (OUT / 'srt_profile.json').write_text(json.dumps(
        [[round(float(a), 1), round(float(b), 2)] for a, b in zip(step, ez)]))
    print(f'srt_profile: {len(step)} points, {d[-1] / 1000:.2f} km, '
          f'start {ez[0]:.1f} m, end {ez[-1]:.1f} m, min {ez.min():.1f}, max {ez.max():.1f}')

    (ROOT / 'data/geo/frame.json').write_text(json.dumps({
        'origin': {'name': 'Liberty Bridge', 'lat': LAT0, 'lon': LON0, 'ground_m': probes['liberty_bridge']},
        'projection': TM,
        'units': 'meters, 1:1 scale',
        'axes': 'Godot 4: X = east, Y = up, Z = south',
        'formula': 'e, n = pyproj.Transformer.from_crs("EPSG:4326", projection, always_xy=True)'
                   '.transform(lon, lat); godot = Vector3(e, elevation_m - origin.ground_m, -n)',
        'approx_formula': 'e = (lon - lon0) * 111320 * cos(radians(lat0)); n = (lat - lat0) * 110574 '
                          '(up to 54 m off at the world corners; use the TM for placement)',
        'bounds_wgs84': {'south': S, 'north': N, 'west': W, 'east': E},
        'heightmap': 'data/elevation/heightmap_4m.json (same TM frame)',
    }, indent=1))


ENV_PAD = f'ST_MakeEnvelope({W - 0.005},{S - 0.005},{E + 0.005},{N + 0.005},4326)'

if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/elevation + data/geo/frame.json")  # b36: real data build only with --write (docs/TESTING.md)
    main()
