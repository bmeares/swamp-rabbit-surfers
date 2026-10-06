#!/usr/bin/env python3
"""Tree canopy + land cover for the game world, from MRLC's public WCS (no key, public domain):

  NLCD Tree Canopy Cover 2021 (USFS, v2021-4, CONUS, 30 m, percent 0..100)
      coverage mrlc_download__nlcd_tcc_conus_2021_v2021-4
  NLCD 2021 Land Cover (MRLC/USGS, CONUS, 30 m, Anderson classes 11..95)
      coverage mrlc_download__NLCD_2021_Land_Cover_L48

Both are clipped (WCS 2.0.1 GetCoverage, native EPSG:5070 Albers, snapped to the 30 m grid) to the game frame's
full road extent (TM x -12.5..12 km, z -17.5..11 km around the Liberty Bridge: roads and bike relations run past the
lat/lon bounds) and written as-is to data/geo/nlcd_tcc_2021.tif and data/geo/nlcd_landcover_2021.tif (8-bit, uncompressed
GeoTIFF; GeoServer omits the tiepoint tags, so data/geo/nlcd_2021.json records the grid: top-left corner, 30 m px, EPSG:5070)
plus the exact request URLs. tools/osm/osm_to_world.py reprojects them onto the game grid (canopy_8m.bin, control map).

    python3 tools/bwg/export_canopy.py        # ~5 s, ~2 MB; needs pyproj + Pillow (+ numpy for the summary)
"""
import json, math, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'data' / 'geo'
WCS = 'https://www.mrlc.gov/geoserver/mrlc_download/wcs'
COVERAGES = {'nlcd_tcc_2021': 'mrlc_download__nlcd_tcc_conus_2021_v2021-4',
             'nlcd_landcover_2021': 'mrlc_download__NLCD_2021_Land_Cover_L48'}
GRID_E, GRID_N = -2493045.0, 3310005.0  # CONUS grid corner (DescribeCoverage: pixel-centre origin -2493030, 3309990)
PX = 30.0
TM = '+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs'
TM_RECT = (-12500.0, 12000.0, -17500.0, 11000.0)  # x0, x1, z0, z1 (Godot: z = -northing)


def bbox_5070():
    from pyproj import Transformer
    t = Transformer.from_crs(TM, 'EPSG:5070', always_xy=True)
    x0, x1, z0, z1 = TM_RECT
    xs, ys = [], []
    for i in range(21):  # the TM rectangle's edges (Albers bends them slightly)
        f = i / 20
        for e, n in ((x0 + (x1 - x0) * f, -z0), (x0 + (x1 - x0) * f, -z1), (x0, -z0 + (z0 - z1) * f), (x1, -z0 + (z0 - z1) * f)):
            a, b = t.transform(e, n)
            xs.append(a)
            ys.append(b)
    ax0 = GRID_E + math.floor((min(xs) - GRID_E) / PX) * PX
    ax1 = GRID_E + math.ceil((max(xs) - GRID_E) / PX) * PX
    ay0 = GRID_N - math.ceil((GRID_N - min(ys)) / PX) * PX
    ay1 = GRID_N - math.floor((GRID_N - max(ys)) / PX) * PX
    return ax0, ax1, ay0, ay1


def main():
    x0, x1, y0, y1 = bbox_5070()
    meta = {'crs': 'EPSG:5070', 'px_m': PX, 'top_left': [x0, y1], 'cols': int(round((x1 - x0) / PX)), 'rows': int(round((y1 - y0) / PX)),
            'tm_rect_godot': TM_RECT, 'license': 'Public domain (U.S. Government work: USDA Forest Service TCC, USGS/MRLC NLCD)',
            'layers': {}}
    for name, cov in COVERAGES.items():
        url = f'{WCS}?service=WCS&version=2.0.1&request=GetCoverage&coverageId={cov}&subset=X({x0},{x1})&subset=Y({y0},{y1})&format=image/geotiff'
        dst = OUT / f'{name}.tif'
        subprocess.run(['curl', '-sfS', '-m', '300', '-o', str(dst), url], check=True)
        from PIL import Image
        im = Image.open(dst)
        assert im.size == (meta['cols'], meta['rows']), (name, im.size, meta)
        meta['layers'][name] = {'file': f'data/geo/{name}.tif', 'coverage': cov, 'request': url}
        try:
            import numpy as np
            a = np.asarray(im)
            print(name, im.size, 'min/mean/max', int(a.min()), round(float(a.mean()), 1), int(a.max()))
        except ImportError:
            print(name, im.size)
    meta['legend_landcover'] = {'11': 'open water', '21': 'developed open space', '22': 'developed low', '23': 'developed medium',
                                '24': 'developed high', '31': 'barren', '41': 'deciduous forest', '42': 'evergreen forest',
                                '43': 'mixed forest', '52': 'shrub/scrub', '71': 'grassland', '81': 'pasture/hay',
                                '82': 'cultivated crops', '90': 'woody wetlands', '95': 'emergent herbaceous wetlands'}
    (OUT / 'nlcd_2021.json').write_text(json.dumps(meta, indent=1))
    print('wrote', OUT / 'nlcd_2021.json')


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/geo canopy")  # b36: real data build only with --write (docs/TESTING.md)
    sys.exit(main())
