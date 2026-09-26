"""Fold assets-src/external/reports/*.json (tools/external/convert.py) into
game/assets/v2/external/<category>/external_catalog.json: our catalog schema (ambient_vehicle_catalog.json style
`modules`: name, path, sha256, triangles, textures, metadata, lod1) plus `source` (pack + URL), `licence`,
`pack` and `replaces` (the id of our asset it could stand in for; "" = fills a gap we have no asset for)."""
import json, hashlib
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
REP = ROOT / 'assets-src/external/reports'
SRC = json.loads((ROOT / 'assets-src/external/SOURCES.json').read_text()) if (ROOT / 'assets-src/external/SOURCES.json').exists() else {}
cats = {}
for f in sorted(REP.glob('*.json')):
    r = json.loads(f.read_text())
    m = {'name': r['id'], 'path': r['lod0']['asset'], 'sha256': r['lod0']['sha256'], 'triangles': r['lod0']['triangles'],
         'textures': r.get('textures', {}), 'pack': r['pack'], 'source': {'pack': SRC.get(r['pack'], {}).get('title', r['pack']),
         'url': r['source_url'], 'file': r['src']}, 'licence': r['licence'], 'replaces': r.get('replaces', ''),
         'metadata': dict(r.get('metadata', {}), size_m=r.get('size_m'), kind=r.get('kind', ''))}
    if 'lod1' in r:
        m['lod1'] = {'asset': r['lod1']['asset'], 'sha256': r['lod1']['sha256'], 'triangles': r['lod1']['triangles']}
    if r['category'] == 'wildlife':
        m['metadata']['animations'] = sorted(r.get('clips', {}))
        m['metadata']['clip_map'] = r.get('clips', {})
        m['metadata']['clips_missing'] = r.get('clips_missing', [])
    if r['category'] == 'foliage':
        m['metadata']['height_m'] = r.get('height_m')
        m['metadata']['wind'] = 'vertex colour R: trunk 0..0.2, leaves 0.5..1 (foliage_wind.gdshader)'
        imp = ROOT / 'game/assets/v2/external/foliage' / (r['id'] + '_impostor.json')
        if imp.exists():
            m['impostor'] = {'json': str(imp.relative_to(ROOT)), 'sha256': hashlib.sha256(imp.read_bytes()).hexdigest()}
    cats.setdefault(r['category'], []).append(m)
for c, mods in cats.items():
    out = ROOT / 'game/assets/v2/external' / c / 'external_catalog.json'
    out.write_text(json.dumps({'schema_version': 1, 'units': 'metres', 'up': '+Y', 'front': '-Z', 'origin': 'ground centre',
                               'note': 'CC0 external packs converted by tools/external/convert.py; evaluation in docs/CHECKPOINT-external.md',
                               'modules': mods}, indent=1) + '\n')
    print(c, len(mods))
