#!/usr/bin/env bash
# Re-read every tools/bwg output and assert it is sane. Offline: no DB access.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 - <<'PY'
import json, sys
sys.path.insert(0, 'tools/bwg')
from pathlib import Path
import numpy as np
from PIL import Image
from export_layers import LAYERS, REQUIRED, W, S, E, N, walk
fail = 0
def check(ok, msg):
    global fail
    print(('ok   ' if ok else 'FAIL ') + msg); fail += not ok
eps = 1e-6
for name in LAYERS:
    p = Path(f'data/geo/{name}.geojson')
    if not p.exists():
        check(name not in REQUIRED, f'{name}: missing file'); continue
    fs = json.loads(p.read_text())['features']
    pts = np.array([c[:2] for f in fs for g in f['geometry'].get('geometries', [f['geometry']])
                    for c in walk(g['coordinates'])]).reshape(-1, 2)
    inb = len(pts) and pts[:, 0].min() >= W - eps and pts[:, 0].max() <= E + eps \
        and pts[:, 1].min() >= S - eps and pts[:, 1].max() <= N + eps
    check((len(fs) > 0 or name not in REQUIRED) and bool(inb),
          f'{name}: {len(fs)} rows, {p.stat().st_size / 1e6:.1f} MB, in bounds={bool(inb)}')
# ponytail: duke.lighting has 64,885 rows county-wide but only ~21.4k inside the world bounds
# (20,246 after dedupe), so the asked-for "> 40k" cannot hold in-bounds; 20k is the floor.
n = len(json.loads(Path('data/geo/duke_lighting.geojson').read_text())['features'])
check(n > 20000, f'duke_lighting: {n} rows (> 20000)')
from export_layers import ICONIC_ALL
tc = json.loads(Path('data/geo/trail_counters.geojson').read_text())['features']
check(len(tc) >= 4 and all(f['properties']['name'] and f['properties']['heading'] is not None for f in tc),
      f"trail_counters: {len(tc)} sites (>= 4): {', '.join(f['properties']['name'] for f in tc)}")
feats = lambda n: json.loads(Path(f'data/geo/{n}.geojson').read_text())['features']
man = feats('neighborhoods_manual')
xy = np.array([c for f in man for c in f['geometry']['coordinates'][0]])
check(all(f['properties']['approx'] is True and 5 <= len(f['geometry']['coordinates'][0]) - 1 <= 8 for f in man)
      and xy[:, 0].min() >= W and xy[:, 0].max() <= E and xy[:, 1].min() >= S and xy[:, 1].max() <= N,
      f'neighborhoods_manual: {len(man)} approx polygons, 5-8 vertices, in bounds')
seen = {str(p.get(k)).lower() for n in ('neighborhoods', 'neighborhoods_manual', 'parks')
        for f in feats(n) for p in [f['properties']] for k in ('iconic', 'name')}
missing = [n for n in ICONIC_ALL if n.lower() not in seen]
check(not missing, f'iconic neighborhoods: {len(ICONIC_ALL) - len(missing)}/{len(ICONIC_ALL)} present, missing={missing}')
parks = {f['properties']['name']: f for f in feats('parks')}
must = ['Ella Mae Logan Park', 'Henry Bacon McKoy Park', 'Railroad Mini-Park', 'Augusta Circle Park',
        'Pinckney-Fludd Park', 'Gatlin Park', 'Newtown Park', 'Cleveland Park']
bad = [m for m in must if m not in parks or parks[m]['properties']['geometry'] != 'polygon']
check(not bad and all(f['properties']['park_class'] for f in parks.values()),
      f'parks: {len(must) - len(bad)}/{len(must)} must-have parks as polygons, all classed; bad={bad}')
meta = json.loads(Path('data/elevation/heightmap_4m.json').read_text())
img = Image.open('data/elevation/heightmap_4m.png')
check(img.size == (meta['width'], meta['height']) and img.mode.startswith('I;16'),
      f"heightmap {img.size} mode={img.mode} vs json {meta['width']}x{meta['height']}")
h = meta['min_m'] + np.asarray(img, dtype=np.float64) / 65535 * meta['vertical_scale_m']
from pyproj import Transformer
frame = json.loads(Path('data/geo/frame.json').read_text())
tm = Transformer.from_crs('EPSG:4326', frame['projection'], always_xy=True)
def at(lat, lon):
    e, n = tm.transform(lon, lat)
    return h[int((-n - meta['top_left_z_m']) / meta['px_m']), int((e - meta['top_left_x_m']) / meta['px_m'])]
for label, (lat, lon), lo, hi in [('Liberty Bridge', (34.84545, -82.40113), 260, 300),
                                  ('Main St downtown', (34.8508, -82.3988), 290, 320),
                                  ('Paris Mtn summit', (34.9417, -82.4113), 600, 640)]:
    v = at(lat, lon); check(lo <= v <= hi, f'{label}: {v:.1f} m (expect {lo}-{hi})')
check(600 <= meta['max_m'] <= 640 and 200 <= meta['min_m'] <= 280,
      f"heightmap min={meta['min_m']} max={meta['max_m']} mean={h.mean():.1f}")
prof = json.loads(Path('data/elevation/srt_profile.json').read_text())
check(len(prof) > 100 and prof[-1][0] > 15000 and all(230 < z < 400 for _, z in prof),
      f'srt_profile: {len(prof)} pts, {prof[-1][0] / 1000:.1f} km, {min(z for _, z in prof):.0f}-{max(z for _, z in prof):.0f} m')
big = [f'{p} {p.stat().st_size / 1e6:.1f} MB' for p in Path('data').rglob('*') if p.is_file() and p.stat().st_size > 40e6]
print('over 40 MB:', big or 'none')
print('FAILED' if fail else 'ALL OK'); sys.exit(1 if fail else 0)
PY
