"""Write game/assets/v2/vehicles/opus_catalog.json and add (never rewrite) the four Opus entries in
assets-src/asset_manifest.json. Run after check_opus_vehicles.py (reads renders/check_report.json)."""
from pathlib import Path
import json, hashlib, struct, fcntl
ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
VEH = ROOT / 'game/assets/v2/vehicles'
rep = json.loads((HERE / 'renders/check_report.json').read_text())


def tex():
    out = {}
    for s in ('albedo', 'normal', 'orm', 'emissive'):
        p = VEH / f'trolley_{s}.png'; b = p.read_bytes()
        out[s] = {'file': str(p.relative_to(ROOT)), 'sha256': hashlib.sha256(b).hexdigest(), 'size': list(struct.unpack('>II', b[16:24]))}
    return out


T_META = {
    'kind': 'Greenville downtown heritage trolley (original design; no real fleet logos)',
    'livery': 'red upper body and roof, navy lower body, cream belt rail, gold pinstripes and GREENVILLE lettering',
    'size_m': {'length': 9.03, 'width_body': 2.5, 'width_mirrors': 2.93, 'height': 3.22},
    'wheel_radius_m': 0.5,
    'wheel_axes': 'wheel_fl/fr/rl/rr are mesh nodes with origin at the hub; spin about local X: rotation.x = -distance / 0.5 rolls forward (-Z)',
    'door': 'door_front is a mesh node hinged at the front jamb (right/curb side, +X); rotate about local Y, positive opens outward (~1.2 rad)',
    'bell': 'bell is a mesh node pivoting at its yoke on the front roof; swing about local X or Z',
    'markers': 'driver and seat_1..seat_6 sit at cushion top (pelvis over cushion), facing -Z; headlight_*/taillight_* at the lens; board_point on the ground at the front door',
    'emissive': 'headlights, tail/marker lamps, destination boards, clerestory glass, ceiling lamps, faintly lit interior wood; KHR_materials_emissive_strength 2.0; world_builder night multiplier applies',
    'collision': 'None in the glb; runtime vehicle/controller collision',
    'double_sided': True,
    'replaces': 'greenlink_bus.glb stand-in tinted cream in crowd/trolley.gd (code still drives skeleton bones wheel_front_L etc.; needs switching to these node names)',
    'style': 'Firewatch/Sable/A Short Hike: flat colour blocks, crisp procedural trim, no photo textures',
    'source': 'assets-src/vehicles/build_trolley.py (+ trolley_textures.py, trolley_layout.py, opus_mesh.py)',
}
S_META = {
    'kind': 'downtown trolley stop sign: navy post, flag blade TROLLEY STOP (legible both sides), FREE route plate, lantern',
    'origin': 'post base (the blade overhangs +X)',
    'front': 'route plate and board_point face -Z (the kerb / road side)',
    'markers': 'sign (blade centre), light (lantern globe, emissive at night), board_point (where riders wait, 1.2 m kerbward)',
    'collision': 'None in the glb; add a runtime capsule r 0.06 m if needed',
    'shares_textures': 'trolley_* atlas',
    'source': 'assets-src/vehicles/build_trolley_stop.py',
}


def module(name, meta):
    r, l = rep[name], rep[name + '_lod1']
    markers = {k: v for k, v in r['markers_godot_m'].items() if k != 'front_reference'}
    markers.update({k: v for k, v in r['pivots_godot_m'].items() if k not in ('trolley_body', 'trolley_stop')})
    return {'name': name, 'path': r['asset'], 'sha256': r['sha256'], 'triangles': r['triangles'],
            'node_triangles': r['node_triangles'], 'visual_bounds_godot_m': r['bounds_godot_m'],
            'markers_godot_m': markers, 'colliders': 0, 'textures': tex(), 'metadata': meta,
            'lod1': {'path': l['asset'], 'sha256': l['sha256'], 'triangles': l['triangles']}}


cat = {'schema_version': 1, 'units': 'metres', 'up': 'Y', 'front': '-Z', 'author': 'Opus (2026-09-25)',
       'modules': [module('trolley', T_META), module('trolley_stop', S_META)]}
(VEH / 'opus_catalog.json').write_text(json.dumps(cat, indent=2) + '\n')

entries = {}
for name, meta, src in (('trolley', T_META, 'trolley'), ('trolley_lod1', dict(T_META, lod_of='trolley'), 'trolley_lod1'),
                        ('trolley_stop', S_META, 'trolley_stop'), ('trolley_stop_lod1', dict(S_META, lod_of='trolley_stop'), 'trolley_stop_lod1')):
    r = rep[name]
    entries['vehicles/' + name] = {'asset': r['asset'], 'bytes': r['bytes'], 'collision_triangles': 0, 'metadata': meta,
        'sha256': r['sha256'], 'source': f'assets-src/vehicles/{src}.blend', 'textures': tex(), 'triangles': r['triangles']}
man = ROOT / 'assets-src/asset_manifest.json'
with man.open('r+') as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    items = json.loads(f.read())
    clash = [k for k in entries if k in items and items[k].get('asset') != entries[k]['asset']]
    assert not clash, clash
    items.update(entries)
    f.seek(0); f.write(json.dumps(items, indent=2, sort_keys=True) + '\n'); f.truncate()
print('catalog + manifest written:', list(entries))
