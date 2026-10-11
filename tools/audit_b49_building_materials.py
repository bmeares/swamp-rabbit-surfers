#!/usr/bin/env python3
"""Audit full City/hero catalog dependencies; untextured City massing is intentional.
Writes evidence to build only. Source photography is reference-only.
"""
import json
from pathlib import Path
import struct
ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
OUT = ROOT / 'build/b49-building-nature'

def glb_json(path):
    with path.open('rb') as stream:
        header = stream.read(20)
        magic, version, length, chunk_length, chunk_type = struct.unpack('<5I', header)
        assert magic == 0x46546c67 and version == 2 and chunk_type == 0x4e4f534a
        return json.loads(stream.read(chunk_length))

def main():
    cat = json.loads((GAME / 'assets/v2/downtown/downtown_catalog.json').read_text())
    heroes = json.loads((GAME / 'data/v3_hero_facades.json').read_text())['entries']
    paths = sorted({p for b in cat['buildings'] for p in [b['path'], b['lod1']]} |
                   {t['path'] for t in cat['tiles']} | {h['model'] for h in heroes})
    missing, external_missing, no_color, no_uv, images = [], [], [], [], 0
    for resource in paths:
        path = GAME / resource.removeprefix('res://')
        if not path.exists():
            missing.append(resource)
            continue
        data = glb_json(path)
        images += len(data.get('images', []))
        for entry in data.get('images', []) + data.get('buffers', []):
            uri = entry.get('uri', '')
            if uri and not uri.startswith('data:') and not (path.parent / uri).exists():
                external_missing.append([resource, uri])
        collision_meshes = {node['mesh'] for node in data.get('nodes', [])
                            if 'mesh' in node and node.get('name', '').endswith(('-colonly', '-convcolonly'))}
        for mesh_index, mesh in enumerate(data.get('meshes', [])):
            if mesh_index in collision_meshes: continue
            for index, primitive in enumerate(mesh['primitives']):
                attrs = primitive['attributes']
                if 'COLOR_0' not in attrs: no_color.append([resource, mesh.get('name'), index])
                if 'TEXCOORD_0' not in attrs: no_uv.append([resource, mesh.get('name'), index])
    report = dict(city_buildings=len(cat['buildings']), merged_tiles=len(cat['tiles']),
                  authored_heroes=len(heroes), unique_glbs=len(paths), missing_glbs=missing,
                  missing_external_dependencies=external_missing, embedded_image_count=images,
                  primitives_without_vertex_color=no_color, primitives_without_uv=no_uv,
                  note='City massing intentionally uses building.gdshader and the shared photo atlas; authored hero skins use vertex colours and procedural material finishes. Absence of image textures alone is not a missing texture.')
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'building-dependencies.json').write_text(json.dumps(report, indent=2) + '\n')
    print(f"Catalog audit: {len(cat['buildings'])} buildings, {len(cat['tiles'])} tiles, {len(heroes)} heroes; {len(paths)} GLBs; missing GLBs={len(missing)}, missing external dependencies={len(external_missing)}, primitives lacking color={len(no_color)}, lacking UV={len(no_uv)}")
    if missing or external_missing: raise SystemExit(1)
if __name__ == '__main__': main()
