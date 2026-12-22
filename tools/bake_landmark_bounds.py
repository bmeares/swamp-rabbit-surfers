#!/usr/bin/env python3
"""Bake the builder's local mesh XZ bounds without importing textures or scenes.

The world builder previously instantiated every landmark just to read each mesh's
local AABB. glTF POSITION min/max metadata supplies the same union directly.
Run after asset edits; web staging runs this after resizing/simplifying assets.
"""
import argparse
import json
import pathlib
import struct


def bounds(path):
    with path.open('rb') as stream:
        magic, version, _ = struct.unpack('<4sII', stream.read(12))
        if magic != b'glTF' or version != 2:
            raise ValueError(f'Unsupported GLB: {path}')
        length, kind = struct.unpack('<II', stream.read(8))
        if kind != 0x4e4f534a:
            raise ValueError(f'Missing JSON chunk: {path}')
        doc = json.loads(stream.read(length))
    boxes = []
    used = {n['mesh'] for n in doc.get('nodes', []) if 'mesh' in n}
    for i in used:
        for primitive in doc['meshes'][i]['primitives']:
            accessor = doc['accessors'][primitive['attributes']['POSITION']]
            if 'min' not in accessor or 'max' not in accessor:
                return None  # runtime fallback for unusual assets
            lo, hi = accessor['min'], accessor['max']
            boxes.append((lo[0], lo[2], hi[0], hi[2]))
    if not boxes:
        return None
    x, z = min(b[0] for b in boxes), min(b[1] for b in boxes)
    return [x, z, max(b[2] for b in boxes) - x, max(b[3] for b in boxes) - z]


# The park itself: its river and falls run on far past it, and must not clear the city beside the water (world_builder lm_rects).
FIXED = {'res://assets/v3/falls_core.glb': [-62, -40, 124, 80]}


def bake(game):
    records = {}
    for path in sorted((game / 'assets').rglob('*.glb')):
        name = 'res://' + path.relative_to(game).as_posix()
        b = FIXED.get(name) or bounds(path)
        if b is not None:
            records[name] = b
    out = game / 'data' / 'landmark_bounds.json'
    # Staging may use hard links: replace, never write through an existing file.
    temp = out.with_suffix('.tmp')
    temp.write_text(json.dumps(records, separators=(',', ':')) + '\n')
    temp.replace(out)
    print(f'Baked {len(records)} mesh bounds: {out}')


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/landmark_bounds.json")  # b36: real data build only with --write (docs/TESTING.md)
    parser = argparse.ArgumentParser()
    parser.add_argument('--game', type=pathlib.Path, default=pathlib.Path(__file__).resolve().parents[1] / 'game')
    bake(parser.parse_args().game)
