"""Structural check for the Opus trolley + trolley_stop deliveries (validate_assets.py hardcodes other
vehicle rigs, so this applies the same generic checks plus this contract's markers and budgets)."""
from pathlib import Path
import sys, json, hashlib, struct, math
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'assets-src'))
from validate_assets import read_glb, accessor

VEH = ROOT / 'game/assets/v2/vehicles'
TROLLEY_NODES = {'trolley_body', 'wheel_fl', 'wheel_fr', 'wheel_rl', 'wheel_rr', 'door_front', 'bell', 'driver',
                 'headlight_l', 'headlight_r', 'taillight_l', 'taillight_r', 'board_point', 'front_reference'} | {f'seat_{i}' for i in range(1, 7)}
SPEC = {
    'trolley': (TROLLEY_NODES, 40000, 20000),
    'trolley_lod1': (TROLLEY_NODES, 6000, 1000),
    'trolley_stop': ({'trolley_stop', 'sign', 'light', 'board_point', 'front_reference'}, 10000, 500),
    'trolley_stop_lod1': ({'trolley_stop', 'sign', 'light', 'board_point', 'front_reference'}, 500, 50),
}


def check(name):
    path = VEH / f'{name}.glb'
    doc, buf = read_glb(path)
    need, hi_budget, lo_budget = SPEC[name]
    nodes = {n.get('name'): n for n in doc['nodes']}
    missing = need - set(nodes)
    assert not missing, (name, 'missing nodes', missing)
    coach = 'stop' not in name and doc['materials'][0]['name'] == 'trolley_coach'
    if coach:
        for part in ('door_front', 'trolley_body'):
            glass = nodes[part + '_glazing']
            assert doc['nodes'].index(glass) in nodes[part]['children']
            assert 'translation' not in glass
    tris, pts, per = 0, [], {}
    for n in doc['nodes']:
        if 'mesh' not in n:
            continue
        t = n.get('translation', [0, 0, 0])
        if coach and n['name'].endswith('_glazing'):
            t = nodes[n['name'].removesuffix('_glazing')].get('translation', [0, 0, 0])
        assert 'rotation' not in n and 'scale' not in n, (name, n['name'], 'unapplied transform')
        k = 0
        for p in doc['meshes'][n['mesh']]['primitives']:
            if coach:
                assert p['material'] == int(n['name'].endswith('_glazing'))
            idx = accessor(doc, buf, p['indices']); pos = accessor(doc, buf, p['attributes']['POSITION'])
            assert 'TEXCOORD_0' in p['attributes'] and 'NORMAL' in p['attributes'] and 'TANGENT' in p['attributes']
            assert all(math.isfinite(x) for v in pos for x in v)
            tg = accessor(doc, buf, p['attributes']['TANGENT']); assert all(math.isfinite(x) for v in tg for x in v), (name, 'NaN tangent')
            k += len(idx) // 3
            pts.extend((v[0] + t[0], v[1] + t[1], v[2] + t[2]) for v in pos)
        per[n['name']] = k; tris += k
    assert lo_budget <= tris <= hi_budget, (name, 'budget', tris)
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    assert abs(lo[1]) < .01, (name, 'ground origin', lo[1])
    if 'stop' not in name:  # the stop's origin is its post base; the flag blade overhangs one side
        assert abs((lo[0] + hi[0]) / 2) < .02 and abs((lo[2] + hi[2]) / 2) < .12, (name, 'footprint not centred', lo, hi)
    fr = nodes['front_reference']['translation'][2]
    assert abs(fr - lo[2]) < 1e-3, (name, '-Z front witness', fr, lo[2])
    assert len(doc['materials']) == (2 if coach else 1)
    assert all(m['emissiveFactor'] == [1, 1, 1] for m in doc['materials'])
    if coach:
        paint, glass = doc['materials']
        assert paint.get('alphaMode', 'OPAQUE') == 'OPAQUE'
        assert glass['alphaMode'] == 'BLEND' and glass['doubleSided']
        assert 0 < glass['pbrMetallicRoughness']['baseColorFactor'][3] < 1
    tex = []
    for im in doc['images']:
        p = VEH / im['uri']; data = p.read_bytes(); assert data[:8] == b'\x89PNG\r\n\x1a\n' and 'bufferView' not in im
        w, h = struct.unpack('>II', data[16:24]); assert w <= 1024 and h <= 1024, (name, 'texture over 1K', p.name)
        tex.append(p.name)
    stem = 'trolley_coach' if coach else 'trolley'
    assert tex == [f'{stem}_{s}.png' for s in ('albedo', 'normal', 'orm', 'emissive')], tex
    if name.startswith('trolley') and 'stop' not in name:
        for w in ('wheel_fl', 'wheel_fr', 'wheel_rl', 'wheel_rr'):
            y = nodes[w]['translation'][1]; assert abs(y - .5) < 1e-4, (name, w, 'hub height')
        assert 3.1 < hi[1] < 3.3 and 8.8 < hi[2] - lo[2] < 9.2, (name, 'size', hi[1], hi[2] - lo[2])
    markers = {k: [round(c, 4) for c in v.get('translation', [0, 0, 0])] for k, v in nodes.items() if 'mesh' not in v}
    return {'asset': str(path.relative_to(ROOT)), 'triangles': tris, 'node_triangles': per, 'bounds_godot_m': [lo, hi],
            'markers_godot_m': markers, 'pivots_godot_m': {k: v.get('translation') for k, v in nodes.items() if 'mesh' in v},
            'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'bytes': path.stat().st_size, 'check': 'PASS'}


if __name__ == '__main__':
    out = {n: check(n) for n in SPEC}
    print(json.dumps({k: {kk: vv for kk, vv in v.items() if kk in ('triangles', 'check', 'bounds_godot_m')} for k, v in out.items()}, indent=1))
    (Path(__file__).parent / 'renders' / 'check_report.json').write_text(json.dumps(out, indent=1) + '\n')
