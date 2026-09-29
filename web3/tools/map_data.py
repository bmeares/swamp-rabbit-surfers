#!/usr/bin/env python3
"""Map data for the web full map (UI work, phase 3c): roads, water, building footprints, neighbourhood / park centres, POIs, landmark bands and the
search index, all clipped to the web build's bbox (public/data/meta.json). From game/data. Output: web3/public/ui/map2.json + search.json. No deps."""
import json, os, math
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
G = os.path.join(ROOT, 'game', 'data'); OUT = os.path.join(ROOT, 'web3', 'public', 'ui')
meta = json.load(open(os.path.join(ROOT, 'web3', 'public', 'data', 'meta.json')))
B = meta['bbox']; PAD = 60
def inb(x, z, p=0): return B[0] - p <= x <= B[2] + p and B[1] - p <= z <= B[3] + p
def any_in(pts, p=PAD): return any(inb(x, z, p) for x, z in pts)
def flat(pts, step):
    out = [pts[0]]
    for q in pts[1:]:
        if math.dist(q, out[-1]) >= step: out.append(q)
    if out[-1] != pts[-1]: out.append(pts[-1])
    return [round(v) for q in out for v in q]
world = json.load(open(os.path.join(G, 'world.json')))
places = json.load(open(os.path.join(G, 'places.json')))
CLS = {'motorway': 4, 'trunk': 4, 'primary': 3, 'secondary': 2, 'tertiary': 1}
roads = []
for r in world['roads']:
    if len(r['pts']) >= 2 and any_in(r['pts']): roads.append([CLS.get(r['class'], 0), flat(r['pts'], 6)])
water = [flat(p, 4) for p in world['water'] if len(p) >= 3 and any_in(p, 0) and inb(*p[len(p) // 2], 0)]
river = [flat(l, 8) for l in world['river'] if len(l) >= 2 and any_in(l)]
bld = []
for line in open(os.path.join(G, 'buildings.json')):
    line = line.strip()
    if not line: continue
    b = json.loads(line); pts = b['pts']
    if len(pts) < 3 or not any_in(pts, 0): continue
    xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
    if (max(xs) - min(xs)) * (max(zs) - min(zs)) < 45: continue
    bld.append(flat(pts, 3))
hoods = [[n['name'], round(n['c'][0]), round(n['c'][1]), round(sum(abs(sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r)))) / 2 for r in n.get('rings', [])))]
         for n in places['neighborhoods'] if inb(n['c'][0], n['c'][1], 200)]
parks = [[p['display'], round(p['c'][0]), round(p['c'][1]), p.get('class', 'pocket'), round(p.get('area_ha', 0))] for p in places['parks'] if inb(p['c'][0], p['c'][1], 100)]
rest = json.load(open(os.path.join(G, 'content', 'restaurants.json')))
names = {r['id']: r['name'] for r in rest['restaurants']}
food = [[names.get(k, k.replace('_', ' ').title()), round(v[0]), round(v[1])] for k, v in places.get('restaurants', {}).items() if inb(v[0], v[1])]
bcycle = [[b['name'], round(b['xz'][0]), round(b['xz'][1])] for b in places.get('bcycle', []) if inb(b['xz'][0], b['xz'][1])]
lms = json.load(open(os.path.join(G, 'landmarks.json')))
lm = {l['id']: [l.get('map_band', 2 if (l['id'].startswith('unity_park_') or l.get('statue') or l['id'] in ('reedy_river_falls', 'liberty_bridge', 'main_street')) else 1), 1 if l.get('statue') else 0] for l in lms}
json.dump({'bb': B, 'roads': roads, 'water': water, 'river': river, 'bld': bld, 'hoods': hoods, 'parks': parks, 'food': food, 'bcycle': bcycle, 'lm': lm},
          open(os.path.join(OUT, 'map2.json'), 'w'), separators=(',', ':'))
print(len(roads), 'roads', len(water), 'water', len(river), 'river', len(bld), 'buildings', len(hoods), 'hoods', len(parks), 'parks', len(food), 'food', len(bcycle), 'bcycle')
ALIAS = {'st': 'street', 'rd': 'road', 'ave': 'avenue', 'blvd': 'boulevard', 'n': 'north', 's': 'south', 'e': 'east', 'w': 'west'}
import re
def key(v): return ' '.join(ALIAS.get(w, w) for w in re.sub(r'[^a-z0-9]+', ' ', v.lower()).split())
si = json.load(open(os.path.join(G, 'search_index.json')))['entries']
KI = {'address': 0, 'street': 1, 'business': 2, 'neighborhood': 3, 'park': 4, 'landmark': 5}
sr = [[e['name'], KI.get(e['kind'], 2), round(e['xz'][0]), round(e['xz'][1])] for e in si if inb(e['xz'][0], e['xz'][1])]
json.dump(sr, open(os.path.join(OUT, 'search.json'), 'w'), separators=(',', ':'), ensure_ascii=False)
print(len(sr), 'search entries')
