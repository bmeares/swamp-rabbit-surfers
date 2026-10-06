#!/usr/bin/env python3
"""Data for city life (phase 2a): named NPCs with their schedule resolved to web-map coordinates, and the food spots (restaurants + ambient
food) inside the web map for patio diners. Output: web3/public/life/life.json. Run once (output is committed); no deps.
Place resolution mirrors game/content/content.gd place(): landmark id, hammock spot, restaurant, park, neighborhood centroid, wander:<area>."""
import json, os, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
G = os.path.join(ROOT, 'game', 'data')
OUT = os.path.join(ROOT, 'web3', 'public', 'life'); os.makedirs(OUT, exist_ok=True)
meta = json.load(open(os.path.join(ROOT, 'web3', 'public', 'data', 'meta.json')))
x0, z0, x1, z1 = meta['bbox']
def inb(p, m=30): return x0 + m < p[0] < x1 - m and z0 + m < p[1] < z1 - m
places = json.load(open(os.path.join(G, 'places.json')))
lms = {l['id']: [l['x'], l['z']] for l in json.load(open(os.path.join(G, 'landmarks.json')))}
npcs = json.load(open(os.path.join(G, 'content', 'npcs.json')))['npcs']
WANDER = {"srt_downtown": "falls_park", "downtown": "main_street", "reedy_river": "falls_park", "srt_north": "trailblazer_park", "srt_furman": "furman_bell_tower",
          "west_end": "fluor_field", "mill_villages": "judson_mill", "east_side": "cultural_corridor", "village_of_west_greenville": "brandon_mill", "greenlink_routes": "hughes_main_library"}
norm = lambda s: re.sub(r'[^a-z0-9]', '', str(s).lower())
def centroid(ring):
    n = len(ring); return [sum(p[0] for p in ring) / n, sum(p[1] for p in ring) / n]
story_places = json.load(open(os.path.join(G, 'content', 'story_places.json')))
def place(pid):
    if pid.startswith('story:'): return story_places.get(pid[6:], {}).get('xz')
    if pid.startswith('wander:'): pid = WANDER.get(pid[7:], 'main_street')
    if pid in lms: return lms[pid]
    for k in ('hammock_spots', 'restaurants'):
        if pid in places[k]: return places[k][pid]
    nid = norm(pid.replace('park:', ''))
    for pk in places['parks']:
        if norm(pk['name']) == nid or norm(pk.get('display', '')) == nid: return pk['c']
    if pid.startswith('neighborhood:'):
        for n in places['neighborhoods']:
            if norm(n['key']) == norm(pid[13:]) or norm(n['name']) == norm(pid[13:]):
                if n['rings']: return centroid(n['rings'][0])
    return None
out = []
for n in npcs:
    if n['id'].startswith('cab_') or n['id'] == 'trolley_driver': continue
    sched = []
    for s in n['schedule']:
        p = place(s['place']); sched.append([s['start_hour'], s['end_hour']] + ([round(p[0], 1), round(p[1], 1)] if p and inb(p) else [None, None]) + [s['place']])
    hp = place(n['home']); home = [round(hp[0], 1), round(hp[1], 1)] if hp and inb(hp) else None
    if not any(s[2] is not None for s in sched) and not home: continue
    out.append({'id': n['id'], 'name': n['name'], 'sex': n.get('sex', 'female'), 'age': n.get('age_band', 'adult'), 'body': n.get('body_type', 'average'), 'outfit': n.get('outfit', ''),
                'style': n.get('outfit_style', ''), 'hair': n.get('hair'), 'face': n.get('face'), 'greet': n.get('greetings', []), 'dlg': n.get('dialogue_id'), 'sched': sched, 'home': home, 'persona': n.get('personality', ''), 'requires': n.get('requires'), 'story': n.get('story', False)})
food, seen = [], set()
for src in (list(places['restaurants'].items()), [(f['name'], f['xz']) for f in places.get('ambient_food', [])]):
    for name, p in src:
        if not inb(p, 10): continue
        k = (round(p[0] / 8), round(p[1] / 8))
        if k in seen: continue
        seen.add(k); food.append([round(p[0], 1), round(p[1], 1), name])
json.dump({'npcs': out, 'food': food}, open(os.path.join(OUT, 'life.json'), 'w'), separators=(',', ':'))
print(len(out), 'npcs', sum(1 for n in out if any(s[2] is not None for s in n['sched'])), 'with an on-map slot;', len(food), 'food spots')
