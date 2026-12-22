#!/usr/bin/env python3
"""Find the street doors downtown where somebody answers the bell (game/content/doorstep.gd). First step of two.

The plain blocks have their doors painted on by game/world/building.gdshader. This walks the same steps for every wall and
writes down each painted door that is no shop and has more than a ground floor over it. A brass plate hangs a step to the
right of it, between the lantern and the next window. The second step goes there and keeps the ones she can reach:

    tools/doorstep_town.py && tools/run_check.sh --fps --timeout=600 doorstep_town_walk     -> game/data/content/street_doors.json

Run both again when the downtown blocks or the doors in building.gdshader have changed.
"""
import collections
import json
import pathlib

import numpy as np

from doorstep_leaves import load, numbers

ROOT = pathlib.Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'game/assets/v2/downtown/downtown_catalog.json'
OUT = ROOT / 'build/street_doors_painted.json'
DOOR = .56          # half a door, m
PLATE = 1.06        # m from the middle of the door to the middle of the plate
SHOP, COTTAGE, WORKSHOP = 1, 2, 5


def bays(seed, wide, high, c):
    """building.gdshader, vertex(): kind of house, width and number of the bays, bays of one house, where the first begins."""
    r = np.modf(seed * np.array([7.13, 13.37, 31.7, 53.9]))[0]
    brick = c[0] - c[1] > .15
    cool = c[2] > c[0] + .03
    grey = not cool and abs(c[0] - c[2]) < .1
    shed, low = high < 4.8, high < 7.7
    modern = cool or (grey and c[1] < .85 and high > 11.5 and r[0] > .45)
    workshop = low and not shed and (r[0] > .35 if grey and c[1] < .85 else r[0] > .86)
    cottage = low and not workshop and (shed or r[0] < .6)
    flats = not modern and high > 10 and r[0] > .66
    shop = not cottage and not workshop and not modern and not flats and r[3] < .7
    pairs = r[1] > .55
    bay, unit, style = 3.1 if pairs else 2.3, (2 if pairs else 3) if shop else 5, SHOP if shop else 0
    if cottage: bay, unit, style = 2.7, 4, COTTAGE
    elif workshop: bay, unit, style = 3.6, 3, WORKSHOP
    elif modern: bay, style = (3.3, 3) if r[1] < .5 else (1.9, 6)
    elif flats: bay, unit, style = 3.7, 3, 4
    even = wide - wide % 2 if wide > 12 else wide
    n = np.floor((even - .2) / bay)
    if style == SHOP and n >= unit: n = np.floor(n / unit + .5) * unit
    if wide < 4 and high > 14: n = 0
    unit = min(unit, max(n, 1))
    return style, (even - .1) / max(n, 1), int(n), int(unit), .8 if wide > 12 else .3


def painted_doors(path):
    doc, raw = load(path)
    out = []
    for mesh in doc['meshes']:
        for part in mesh['primitives']:
            if 'TEXCOORD_1' not in part['attributes']: continue
            at = {k: numbers(doc, raw, i) for k, i in part['attributes'].items()}
            faces = numbers(doc, raw, part['indices']).reshape(-1, 3)
            walls = collections.defaultdict(list)
            for f in faces:
                n = at['NORMAL'][f[0]]
                if abs(n[1]) > .5: continue
                uv, top = at['TEXCOORD_0'][f[0]], at['TEXCOORD_1'][f[0]]
                walls[(round(float(uv[0]), 3), round(float(n[0]), 2), round(float(n[2]), 2), round(float(top[0]), 2), round(float(top[1]), 2),
                       round(float(at['POSITION'][f[0]] @ n), 1))].append(f)
            for key, wall in walls.items():
                wide, seed = np.floor(key[0]), key[0] % 1
                high = key[4] - key[3]
                if high < 3.4: continue
                style, bay, n, unit, start = bays(seed, wide, high, at['COLOR_0'][wall[0][0]][:3].astype(float))
                flat = [(at['TEXCOORD_0'][f][:, 1].astype(float), at['POSITION'][f].astype(float)) for f in wall]
                along = max(flat, key=lambda w: np.ptp(w[0]))
                i, j = int(np.argmin(along[0])), int(np.argmax(along[0]))
                if along[0][j] - along[0][i] < .5: continue
                way = (along[1][j] - along[1][i]) * [1, 0, 1] / (along[0][j] - along[0][i])
                normal = at['NORMAL'][wall[0][0]].astype(float)
                right = np.array([normal[2], 0, -normal[0]])
                side = 1 if way @ right > 0 else -1
                for col in range(n):
                    if col % unit != unit // 2: continue
                    m = (col + .5) * bay + start
                    # the wall is really there, from beside the door to beyond the plate
                    if not all(covered(flat, m + side * x, y) for x in (-DOOR, 0, PLATE + .12) for y in (.4, 2.4)): continue
                    p = along[1][i] + way * (m - along[0][i]) + right * PLATE
                    out.append([style, p[0], p[2], normal[0], normal[2], key[3]])
    return out


def covered(flat, m, up):      # the models stand on their own grade, at y 0
    for u, p in flat:
        y = p[:, 1]
        d = [(u[(k + 1) % 3] - u[k]) * (up - y[k]) - (y[(k + 1) % 3] - y[k]) * (m - u[k]) for k in range(3)]
        if min(d) >= -1e-3 or max(d) <= 1e-3: return True
    return False


def main():
    blocks = {}
    kinds = collections.Counter()
    for b in json.loads(CATALOG.read_text())['buildings']:
        if b['kind'] != 'building': continue
        x, _, z = b['position']
        doors = []
        for style, dx, dz, nx, nz, base in painted_doors(ROOT / 'game' / b['path'].removeprefix('res://')):
            kinds[style] += 1
            if style in (SHOP, COTTAGE, WORKSHOP): continue
            doors.append([round(float(v), 3) for v in (x + dx, z + dz, nx, nz, base)])
        if doors: blocks[b['slug']] = doors
    OUT.write_text(json.dumps(blocks))
    print(f'{sum(map(len, blocks.values()))} street doors on {len(blocks)} blocks, all painted doors by style: {dict(sorted(kinds.items()))}')


if __name__ == '__main__':
    main()
