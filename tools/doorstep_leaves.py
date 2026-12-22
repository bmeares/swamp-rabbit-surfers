#!/usr/bin/env python3
"""Measure the front doors of the house models for the doors that answer (game/content/doorstep.gd).

For every module in house_catalog.json: how far behind its entrance marker the door stands (m), and its paint. The result
is the "leaf" table at the end of game/data/content/doorsteps.json. Run it after a house model is added or changed. A model
without a line there gets the usual .28 m and a dark red door.
"""
import json
import pathlib
import struct

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1] / 'game'
HOUSES = ROOT / 'assets/v2/buildings'
WORDS = ROOT / 'data/content/doorsteps.json'
TYPES = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
PARTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
HALF, TALL = .53, 2.2      # m: the leaf itself, the same in all models


def load(path):
    raw = path.read_bytes()
    length = struct.unpack('<I', raw[12:16])[0]
    return json.loads(raw[20:20 + length]), raw[28 + length:]


def numbers(doc, raw, index):
    a = doc['accessors'][index]
    view = doc['bufferViews'][a['bufferView']]
    kind, wide = np.dtype(TYPES[a['componentType']]), PARTS[a['type']]
    start = view.get('byteOffset', 0) + a.get('byteOffset', 0)
    step = view.get('byteStride', 0) or kind.itemsize * wide
    return np.ndarray((a['count'], wide), kind, raw, start, (step, kind.itemsize))


def linear(c):
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def leaf(module):
    name = module['name']
    doc, raw = load(HOUSES / f'{name}.glb')
    part = next(m for m in doc['meshes'] if m['name'] == name)['primitives'][0]
    at = {k: numbers(doc, raw, i) for k, i in part['attributes'].items()}
    faces = numbers(doc, raw, part['indices']).reshape(-1, 3)
    corner = at['POSITION'].astype(float)[faces]
    door = module['markers_godot_m']['entrance']
    low, high = corner.min(1) - door, corner.max(1) - door
    found = (at['NORMAL'][faces].mean(1)[:, 2] < -.9) & (abs(low[:, 0] + HALF) < .01) & (abs(high[:, 0] - HALF) < .01) & (high[:, 1] > TALL)
    face = np.where(found)[0][0]
    albedo = np.asarray(Image.open(HOUSES / f'{name}_albedo.png').convert('RGB')) / 255
    u, v = at['TEXCOORD_0'][faces[face]].mean(0) % 1
    paint = linear(albedo[int(v * albedo.shape[0]), int(u * albedo.shape[1])]) * at['COLOR_0'][faces[face][0]][:3] / 255
    paint = np.where(paint <= .0031308, paint * 12.92, 1.055 * paint ** (1 / 2.4) - .055)
    return [round(float(low[face, 2]), 2), ''.join('%02x' % round(c * 255) for c in paint)]


def main():
    modules = json.loads((HOUSES / 'house_catalog.json').read_text())['modules']
    lines = ',\n'.join(f'\t"{m["name"]}": {json.dumps(leaf(m))}' for m in modules)
    text = WORDS.read_text()
    text = text[:text.index('"leaf": {')] + '"leaf": {\n' + lines + '\n}\n}\n'
    json.loads(text)
    WORDS.write_text(text)
    print(f'{len(modules)} doors measured')


if __name__ == '__main__':
    main()
