#!/usr/bin/env python3
"""UI data for the web build (owned by the UI work): place polygons (parks + neighbourhoods) for the HUD place label / banner,
and the loading-screen tips, from game/data. Output: web3/public/ui/{places,tips}.json. Run once (outputs are committed); no deps."""
import json, os, math
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'web3', 'public', 'ui'); os.makedirs(OUT, exist_ok=True)
meta = json.load(open(os.path.join(ROOT, 'web3', 'public', 'data', 'meta.json')))
places = json.load(open(os.path.join(ROOT, 'game', 'data', 'places.json')))

def thin(ring, step=10.0):
    out = [ring[0]]
    for p in ring[1:]:
        if math.dist(p, out[-1]) >= step: out.append(p)
    return [[round(x), round(z)] for x, z in out] if len(out) >= 3 else None

items = []
for kind, key, rank in (('parks', 'display', 0), ('neighborhoods', 'name', 1)):
    for e in places[kind]:
        rings = [r for r in (thin(r) for r in e.get('rings', [])) if r]
        if not rings: continue
        xs = [p[0] for r in rings for p in r]; zs = [p[1] for r in rings for p in r]
        items.append({'n': e.get(key) or e.get('name'), 'k': rank, 'b': [min(xs), min(zs), max(xs), max(zs)], 'r': rings})
json.dump(items, open(os.path.join(OUT, 'places.json'), 'w'), separators=(',', ':'))
tips = json.load(open(os.path.join(ROOT, 'game', 'data', 'content', 'tips.json')))['tips']
json.dump([t['text'] for t in tips], open(os.path.join(OUT, 'tips.json'), 'w'), separators=(',', ':'))
print(len(items), 'places', len(tips), 'tips')

# map data: the Swamp Rabbit Trail centre lines (railbed.json) + bike lanes (places.json)
rb = json.load(open(os.path.join(ROOT, 'game', 'data', 'railbed.json')))
trail = [t for t in (thin(l, 12.0) for l in rb['lines']) if t]
lanes = [[[round(x), round(z)] for x, z in l] for l in places['bike_lanes']]
json.dump({'trail': trail, 'lanes': lanes}, open(os.path.join(OUT, 'map.json'), 'w'), separators=(',', ':'))
print(len(trail), 'trail lines', len(lanes), 'lanes')
